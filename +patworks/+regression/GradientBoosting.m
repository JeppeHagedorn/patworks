classdef GradientBoosting < patworks.regression.internal.NativeRegressorBase
    %GradientBoosting - Sum of small regression trees fitted to residuals (boosting)
    %   OBJ = patworks.regression.GradientBoosting(NumTrees=T) creates an
    %   unfitted least-squares gradient boosting model; FITTED =
    %   fit(OBJ,X,Y) (or fit(OBJ,D) for SpectralData D with one response)
    %   starts from the mean response and adds T shallow regression trees,
    %   each fitted to the current residuals and shrunk by LearningRate
    %   (Friedman 2001); predict(FITTED,XNEW) sums them. Use it for
    %   nonlinear and interacting effects when you can tune it (NumTrees
    %   with LearningRate, MaxDepth) by cross-validation; it usually
    %   predicts better than RandomForest but overfits if untuned. For full
    %   spectra with a linear response use PLS.
    %
    %   Options:
    %       NumTrees              - number of boosting stages (100)
    %       LearningRate          - shrinkage nu of every tree (0.1); smaller
    %                               needs more trees and generalises better
    %       MaxDepth              - depth of each tree (3; 1 = stumps,
    %                               additive model)
    %       MinLeafSize           - fewest rows in a leaf (1)
    %       MaxNumSplits          - most splits per tree (Inf)
    %       NumPredictorsToSample - variables tried at each split: "all"
    %                               (default) or a positive integer
    %       Subsample             - share of rows drawn without replacement
    %                               for each tree (1; < 1 is stochastic
    %                               gradient boosting, Friedman 2002)
    %       NumBins               - candidate split points per variable (256;
    %                               Inf = exact CART)
    %       ValidationFraction    - share of rows held out for early stopping
    %                               (0 = off)
    %       NumIterationsNoChange - stop when the validation loss has not
    %                               improved for this many trees (10)
    %       Seed                  - seed of the random streams (2300)
    %
    %   Properties (after fit):
    %       Trees              - cell of fitted trees (leaf values are
    %                            already multiplied by LearningRate)
    %       InitialPrediction  - mean calibration response
    %       NumTreesFitted     - trees kept (the best stage with early
    %                            stopping)
    %       TrainLoss          - mean squared error on the rows used for
    %                            fitting after each stage
    %       ValidationLoss     - same on the held-out rows (early stopping)
    %       ValidationRows     - held-out rows (logical, n-by-1)
    %       ImpurityImportance - 1-by-p squared-error decrease per variable,
    %                            summed over trees (before shrinkage)
    %       BinEdges           - candidate split points of each variable
    %                            (see NumBins): one column per variable,
    %                            padded with Inf
    %
    %   Methods: predict; predictStages(FITTED,X) (n-by-NumTreesFitted
    %   predictions after 1, 2, ... trees, to choose NumTrees);
    %   diagnostics; score(X,Y,SampleWeights=W) (R²). Methods take
    %   SpectralData or a matrix; fit and predict take Metadata=M from a
    %   pipeline and ignore it.
    %
    %   Notes:
    %       Least-squares boosting: residuals r = y - F, a tree with leaf
    %       means of r, F = F + LearningRate*tree. With LearningRate=1 and
    %       one tree it is a single CART tree.
    %       Random draws (the validation rows, then the subsample of tree m)
    %       come from substreams 1 and m+1 of an mrg32k3a stream seeded with
    %       Seed; the global random state is not used. Boosting is
    %       sequential, so there is no NJobs.
    %       Early stopping keeps the stage with the lowest validation loss;
    %       the held-out rows are not used to fit any tree, but the result
    %       is still a calibration estimate: validate on a test set.
    %       One response only. For class labels use
    %       classification.GradientBoosting (deviance loss).
    %       References: Friedman (2001) Ann. Stat. 29, 1189-1232; Friedman
    %       (2002) Comput. Stat. Data Anal. 38, 367-378.
    %       Guide: docs/MODELS.md (tree ensembles).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       model = fit(patworks.regression.GradientBoosting(NumTrees=200, LearningRate=0.05, MaxDepth=2), cal);
    %       patworks.plot.predicted(model, cal, d.role("test"));
    %
    %   See also patworks.regression.RandomForest, patworks.regression.PLS,
    %   patworks.classification.GradientBoosting,
    %   patworks.modelSelection.gridSearch

    properties (SetAccess = private)
        NumTrees = 100 % Number of boosting stages
        LearningRate = 0.1 % Shrinkage of every tree
        MaxDepth = 3 % Depth of each tree
        MinLeafSize = 1 % Fewest rows per leaf
        MaxNumSplits = Inf % Most splits per tree
        NumPredictorsToSample = "all" % Variables tried per split
        Subsample = 1 % Share of rows per tree
        NumBins = 256 % Candidate split points per variable
        ValidationFraction = 0 % Share of rows held out for early stopping
        NumIterationsNoChange = 10 % Patience of early stopping
        Seed = 2300 % Seed of the random streams
        Trees = {} % Fitted trees, leaf values times LearningRate
        InitialPrediction = [] % Mean calibration response
        NumTreesFitted = 0 % Trees kept
        TrainLoss = [] % Training MSE per stage
        ValidationLoss = [] % Validation MSE per stage
        ValidationRows = [] % Held-out rows for early stopping
        ImpurityImportance = [] % Squared-error decrease per variable
        BinEdges = [] % Candidate split points
    end

    methods
        function obj = GradientBoosting(options)
            arguments
                options.NumTrees (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 100
                options.LearningRate (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive,mustBeLessThanOrEqual(options.LearningRate,1)} = 0.1
                options.MaxDepth (1,1) {mustBeNumeric,mustBeReal,mustBePositive,mustBeWholeOrInf(options.MaxDepth)} = 3
                options.MinLeafSize (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 1
                options.MaxNumSplits (1,1) {mustBeNumeric,mustBeReal,mustBePositive,mustBeWholeOrInf(options.MaxNumSplits)} = Inf
                options.NumPredictorsToSample {mustBeSampleCount(options.NumPredictorsToSample)} = "all"
                options.Subsample (1,1) {mustBeNumeric,mustBeReal,mustBePositive,mustBeLessThanOrEqual(options.Subsample,1)} = 1
                options.NumBins (1,1) {mustBeNumeric,mustBeReal,mustBeGreaterThanOrEqual(options.NumBins,2),mustBeWholeOrInf(options.NumBins)} = 256
                options.ValidationFraction (1,1) {mustBeNumeric,mustBeReal,mustBeNonnegative,mustBeLessThan(options.ValidationFraction,1)} = 0
                options.NumIterationsNoChange (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 10
                options.Seed (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative,mustBeLessThanOrEqual(options.Seed,4294967295)} = 2300
            end
            obj.NumTrees = double(options.NumTrees);
            obj.LearningRate = double(options.LearningRate);
            obj.MaxDepth = double(options.MaxDepth);
            obj.MinLeafSize = double(options.MinLeafSize);
            obj.MaxNumSplits = double(options.MaxNumSplits);
            if isnumeric(options.NumPredictorsToSample)
                obj.NumPredictorsToSample = double(options.NumPredictorsToSample);
            else
                obj.NumPredictorsToSample = "all";
            end
            obj.Subsample = double(options.Subsample);
            obj.NumBins = double(options.NumBins);
            obj.ValidationFraction = double(options.ValidationFraction);
            obj.NumIterationsNoChange = double(options.NumIterationsNoChange);
            obj.Seed = double(options.Seed);
        end

        function obj = fit(obj, X, Y, options)
            %FIT - Add trees fitted to the residuals, stage by stage
            arguments
                obj
                X {patworks.internal.mustBeDataInput}
                Y = []
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            [obj, X, Y] = obj.beginFit(X, Y);
            if size(Y, 2) ~= 1
                error('patworks:regression:MultipleResponses', ...
                    'GradientBoosting fits one response; fit one model per response column.');
            end
            [n, p] = size(X);
            validation = false(n, 1);
            if obj.ValidationFraction > 0
                held = round(obj.ValidationFraction * n);
                if held < 1 || n - held < 2
                    error('patworks:regression:ValidationFraction', ...
                        'ValidationFraction must leave at least one held-out and two fitting rows.');
                end
                stream = patworks.internal.mcStreams(obj.Seed, 1);
                validation(randperm(stream, n, held)) = true;
            end
            fitting = find(~validation);
            if isnumeric(obj.NumPredictorsToSample)
                mtry = min(obj.NumPredictorsToSample, p);
            else
                mtry = p;
            end
            [codes, cuts] = patworks.internal.trees.binPredictors(X(fitting, :), obj.NumBins);
            settings = struct('Criterion', "mse", 'NumClasses', 1, ...
                'MinLeafSize', obj.MinLeafSize, 'MaxDepth', obj.MaxDepth, ...
                'MaxNumSplits', obj.MaxNumSplits, 'NumPredictorsToSample', mtry);
            yFit = Y(fitting);
            m = numel(fitting);
            draw = max(1, min(m, round(obj.Subsample * m)));
            initial = mean(yFit);
            current = repmat(initial, m, 1);
            currentValidation = repmat(initial, nnz(validation), 1);
            trees = cell(obj.NumTrees, 1);
            trainLoss = zeros(1, obj.NumTrees);
            validationLoss = zeros(1, 0);
            importance = zeros(1, p);
            best = Inf;
            bestStage = 0;
            sinceBest = 0;
            stages = 0;
            for stage = 1:obj.NumTrees
                stream = patworks.internal.mcStreams(obj.Seed, stage + 1);
                if draw < m
                    rows = sort(randperm(stream, m, draw)).';
                else
                    rows = (1:m).';
                end
                residual = yFit - current;
                tree = patworks.internal.trees.growTree(codes(rows, :), residual(rows), ...
                    cuts, settings, stream);
                tree.Value = obj.LearningRate * tree.Value;
                trees{stage} = tree;
                current = current + patworks.internal.trees.predictTree(tree, X(fitting, :));
                trainLoss(stage) = mean((yFit - current).^2);
                stages = stage;
                if any(validation)
                    currentValidation = currentValidation + ...
                        patworks.internal.trees.predictTree(tree, X(validation, :));
                    loss = mean((Y(validation) - currentValidation).^2);
                    validationLoss(stage) = loss;
                    if loss < best
                        best = loss;
                        bestStage = stage;
                        sinceBest = 0;
                    else
                        sinceBest = sinceBest + 1;
                        if sinceBest >= obj.NumIterationsNoChange
                            break
                        end
                    end
                end
            end
            kept = stages;
            if any(validation)
                kept = max(bestStage, 1);
            end
            obj.Trees = trees(1:kept);
            % Only the kept trees: early stopping discards the stages after
            % the best one, and their splits are not in the model.
            for stage = 1:kept
                tree = trees{stage};
                splits = tree.Variable > 0;
                importance = importance + accumarray(reshape(tree.Variable(splits), [], 1), ...
                    reshape(tree.Gain(splits), [], 1), [p, 1]).';   % a tree without splits adds nothing
            end
            obj.InitialPrediction = initial;
            obj.NumTreesFitted = kept;
            obj.TrainLoss = trainLoss(1:stages);
            obj.ValidationLoss = validationLoss;
            obj.ValidationRows = validation;
            obj.ImpurityImportance = importance;
            obj.BinEdges = cuts;
            obj.IsFitted = true;
        end

        function Y = predict(obj, X, options)
            %PREDICT - Initial prediction plus the sum of the shrunk trees
            arguments
                obj
                X {patworks.internal.mustBeDataInput}
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            X = obj.predictorMatrix(X);
            Y = repmat(obj.InitialPrediction, size(X, 1), 1);
            for t = 1:numel(obj.Trees)
                Y = Y + patworks.internal.trees.predictTree(obj.Trees{t}, X);
            end
        end

        function Y = predictStages(obj, X)
            %predictStages - Predictions after 1, 2, ... NumTreesFitted trees
            X = obj.predictorMatrix(X);
            Y = zeros(size(X, 1), numel(obj.Trees));
            current = repmat(obj.InitialPrediction, size(X, 1), 1);
            for t = 1:numel(obj.Trees)
                current = current + patworks.internal.trees.predictTree(obj.Trees{t}, X);
                Y(:, t) = current;
            end
        end
    end
end

function mustBeSampleCount(value)
    %mustBeSampleCount - "all" or a positive integer
    isText = (ischar(value) || isstring(value)) && isscalar(string(value)) && ...
        strcmpi(string(value), "all");
    isCount = isnumeric(value) && isscalar(value) && isreal(value) && ...
        isfinite(value) && value >= 1 && value == fix(value);
    if ~(isText || isCount)
        error('patworks:regression:NumPredictorsToSample', ...
            'NumPredictorsToSample must be "all" or a positive integer.');
    end
end

function mustBeWholeOrInf(value)
    %mustBeWholeOrInf - An integer or Inf
    if ~(isinf(value) || value == fix(value))
        error('patworks:regression:NotInteger', 'The value must be an integer or Inf.');
    end
end
