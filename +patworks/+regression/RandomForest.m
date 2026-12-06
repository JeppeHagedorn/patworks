classdef RandomForest < patworks.regression.internal.NativeRegressorBase
    %RandomForest - Average many randomized regression trees (random forest)
    %   OBJ = patworks.regression.RandomForest(NumTrees=T) creates an
    %   unfitted random forest; FITTED = fit(OBJ,X,Y) (or fit(OBJ,D) for
    %   SpectralData D with one response) grows T regression trees, each on
    %   a bootstrap sample of the calibration rows and trying a random
    %   subset of variables at every split (Breiman 2001), and
    %   predict(FITTED,XNEW) averages their predictions. Use it for
    %   nonlinear, threshold-like or interacting effects of a moderate
    %   number of variables (process data, selected bands, PCA/PLS scores),
    %   and for the out-of-bag error and variable importances it gives for
    %   free. For full spectra with a linear response PLS is usually more
    %   accurate; GradientBoosting often predicts better after tuning.
    %
    %   Options:
    %       NumTrees              - number of trees (100)
    %       NumPredictorsToSample - variables tried at each split: "auto"
    %                               (default, max(1,floor(p/3))), "all"
    %                               (bagging) or a positive integer
    %       MinLeafSize           - fewest calibration rows in a leaf (5)
    %       MaxDepth              - deepest split level (Inf)
    %       MaxNumSplits          - most splits per tree (Inf)
    %       NumBins               - candidate split points per variable
    %                               (256): variables with more distinct
    %                               values are binned at quantiles; Inf
    %                               tries every midpoint (exact CART)
    %       Bootstrap             - draw n rows with replacement per tree
    %                               (true); false fits every tree on all rows
    %       PermutationImportance - also compute OOB permutation importance
    %                               (false; costs one prediction per tree
    %                               and variable it uses)
    %       Seed                  - seed of the random streams (2300)
    %       NJobs                 - parallel workers over trees ("auto")
    %
    %   Properties (after fit):
    %       Trees              - T-by-1 cell of tree structs (Variable,
    %                            Threshold, Left, Right, Value, ...)
    %       InBag              - n-by-T bootstrap counts (uint16)
    %       OOBPredictions     - n-by-1 out-of-bag predictions: the mean of
    %                            the trees whose bootstrap sample left the
    %                            row out (NaN if every tree used it)
    %       OOBError           - RMSE of OOBPredictions; OOBR2 their R²
    %       ImpurityImportance - 1-by-p squared-error decrease per variable,
    %                            summed over each tree's splits and averaged
    %                            over trees
    %       OOBPermutationImportance - 1-by-p mean increase of the trees'
    %                            OOB mean squared error when the variable is
    %                            permuted (PermutationImportance=true)
    %       BinEdges           - candidate split points (see NumBins)
    %       NumPredictorsSampled, Execution
    %
    %   Methods: predict; diagnostics(X,Y) (predictions, residuals,
    %   metrics, TreeStd: the SD of the tree predictions per sample);
    %   score(X,Y,SampleWeights=W) (R²). Methods take SpectralData or a
    %   matrix; fit and predict take Metadata=M from a pipeline and ignore it.
    %
    %   Notes:
    %       Tree t draws its bootstrap sample, the variables tried at each
    %       node and its permutations from substream t of an mrg32k3a stream
    %       seeded with Seed, so results depend on Seed only, not on NJobs or
    %       the global random state.
    %       Trees split on "x <= threshold" with the squared-error criterion
    %       (CART; Breiman et al. 1984). Split search is vectorised over the
    %       sampled variables with binned histograms, so the cost per node
    %       is O(rows*mtry); with NumBins at least the number of distinct
    %       values the trees are exact CART trees.
    %       One response only; fit one forest per response.
    %       The OOB error is a nearly unbiased estimate of the prediction
    %       error for rows like the calibration rows (Breiman 2001); with
    %       replicate spectra of a sample it is optimistic, as random CV is.
    %       Reference: Breiman (2001) Random forests, Mach. Learn. 45, 5-32.
    %       Guide: docs/MODELS.md (tree ensembles).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       model = fit(patworks.regression.RandomForest(NumTrees=50, NJobs=1), cal);
    %       fprintf("OOB RMSE %.3f\n", model.OOBError);
    %       patworks.plot.predicted(model, cal, d.role("test"));
    %
    %   See also patworks.regression.GradientBoosting,
    %   patworks.classification.RandomForest, patworks.regression.PLS,
    %   patworks.explain.permutationImportance

    properties (SetAccess = private)
        NumTrees = 100 % Number of trees
        NumPredictorsToSample = "auto" % Variables tried per split
        MinLeafSize = 5 % Fewest rows per leaf
        MaxDepth = Inf % Deepest split level
        MaxNumSplits = Inf % Most splits per tree
        NumBins = 256 % Candidate split points per variable
        Bootstrap = true % Bootstrap rows per tree
        PermutationImportance = false % Compute OOB permutation importance
        Seed = 2300 % Seed of the per-tree substreams
        NJobs = "auto" % Parallel workers over trees
        Trees = {} % Fitted trees
        InBag = zeros(0, 0, 'uint16') % Bootstrap counts, rows by trees
        OOBPredictions = [] % Out-of-bag predictions
        OOBError = NaN % RMSE of the out-of-bag predictions
        OOBR2 = NaN % R² of the out-of-bag predictions
        ImpurityImportance = [] % Mean squared-error decrease per variable
        OOBPermutationImportance = [] % Mean OOB MSE increase per permuted variable
        BinEdges = [] % Candidate split points, bins-1 by variables
        NumPredictorsSampled = 0 % mtry used
        Execution = struct() % Parallel plan of fit
    end

    methods
        function obj = RandomForest(options)
            arguments
                options.NumTrees (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 100
                options.NumPredictorsToSample {mustBeSampleCount(options.NumPredictorsToSample)} = "auto"
                options.MinLeafSize (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 5
                options.MaxDepth (1,1) {mustBeNumeric,mustBeReal,mustBeNonnegative,mustBeWholeOrInf(options.MaxDepth)} = Inf
                options.MaxNumSplits (1,1) {mustBeNumeric,mustBeReal,mustBeNonnegative,mustBeWholeOrInf(options.MaxNumSplits)} = Inf
                options.NumBins (1,1) {mustBeNumeric,mustBeReal,mustBeGreaterThanOrEqual(options.NumBins,2),mustBeWholeOrInf(options.NumBins)} = 256
                options.Bootstrap (1,1) {mustBeA(options.Bootstrap,'logical')} = true
                options.PermutationImportance (1,1) {mustBeA(options.PermutationImportance,'logical')} = false
                options.Seed (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative,mustBeLessThanOrEqual(options.Seed,4294967295)} = 2300
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
            end
            obj.NumTrees = double(options.NumTrees);
            obj.NumPredictorsToSample = sampleCountValue(options.NumPredictorsToSample);
            obj.MinLeafSize = double(options.MinLeafSize);
            obj.MaxDepth = double(options.MaxDepth);
            obj.MaxNumSplits = double(options.MaxNumSplits);
            obj.NumBins = double(options.NumBins);
            obj.Bootstrap = options.Bootstrap;
            obj.PermutationImportance = options.PermutationImportance;
            obj.Seed = double(options.Seed);
            obj.NJobs = options.NJobs;
        end

        function obj = fit(obj, X, Y, options)
            %FIT - Grow the forest on the calibration rows
            arguments
                obj
                X {patworks.internal.mustBeDataInput}
                Y = []
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            [obj, X, Y] = obj.beginFit(X, Y);
            if size(Y, 2) ~= 1
                error('patworks:regression:MultipleResponses', ...
                    'RandomForest fits one response; fit one forest per response column.');
            end
            [n, p] = size(X);
            mtry = sampleCountFor(obj.NumPredictorsToSample, p, max(1, floor(p / 3)));
            [codes, cuts] = patworks.internal.trees.binPredictors(X, obj.NumBins);
            settings = struct('Criterion', "mse", 'NumClasses', 1, ...
                'MinLeafSize', obj.MinLeafSize, 'MaxDepth', obj.MaxDepth, ...
                'MaxNumSplits', obj.MaxNumSplits, 'NumPredictorsToSample', mtry);
            plan = struct('NumTrees', obj.NumTrees, 'Seed', obj.Seed, 'NJobs', obj.NJobs, ...
                'Bootstrap', obj.Bootstrap, 'PermutationImportance', obj.PermutationImportance);
            [forest, obj.Execution] = patworks.internal.trees.fitForest(X, codes, Y, cuts, settings, plan);

            obj.Trees = {forest.Tree}.';
            obj.InBag = [forest.InBag];
            oob = [forest.OOBValues];
            counted = sum(~isnan(oob), 2);
            obj.OOBPredictions = sum(oob, 2, 'omitnan') ./ counted;
            obj.OOBPredictions(counted == 0) = NaN;
            valid = counted > 0;
            obj.OOBError = NaN;
            obj.OOBR2 = NaN;
            if any(valid)
                residual = Y(valid) - obj.OOBPredictions(valid);
                obj.OOBError = sqrt(mean(residual.^2));
                if nnz(valid) > 1
                    total = sum((Y(valid) - mean(Y(valid))).^2);
                    obj.OOBR2 = 1 - sum(residual.^2) / max(total, realmin);
                end
            end
            importance = zeros(1, p);
            for t = 1:numel(forest)
                tree = forest(t).Tree;
                splits = tree.Variable > 0;
                importance = importance + accumarray(reshape(tree.Variable(splits), [], 1), ...
                    reshape(tree.Gain(splits), [], 1), [p, 1]).';   % a tree without splits adds nothing
            end
            obj.ImpurityImportance = importance / numel(forest);
            obj.OOBPermutationImportance = [];
            if obj.PermutationImportance
                hasOOB = [forest.HasOOB];
                permutation = vertcat(forest.Permutation);
                obj.OOBPermutationImportance = mean(permutation(hasOOB, :), 1);
            end
            obj.BinEdges = cuts;
            obj.NumPredictorsSampled = mtry;
            obj.NumSamples = n;
            obj.IsFitted = true;
        end

        function Y = predict(obj, X, options)
            %PREDICT - Average the tree predictions
            arguments
                obj
                X {patworks.internal.mustBeDataInput}
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            Y = mean(obj.treePredictions(X), 2);
        end

        function data = diagnostics(obj, X, Y, options)
            %DIAGNOSTICS - Predictions, residuals, metrics and tree spread
            arguments
                obj
                X
                Y = []
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
            end
            data = diagnostics@patworks.regression.internal.NativeRegressorBase(obj, X, Y, ...
                Metadata=options.Metadata);
            data.TreeStd = std(obj.treePredictions(X), 0, 2);
        end
    end

    methods (Access = private)
        function values = treePredictions(obj, X)
            X = obj.predictorMatrix(X);
            values = zeros(size(X, 1), numel(obj.Trees));
            for t = 1:numel(obj.Trees)
                values(:, t) = patworks.internal.trees.predictTree(obj.Trees{t}, X);
            end
        end
    end
end

function mustBeSampleCount(value)
    %mustBeSampleCount - "auto", "all" or a positive integer
    isText = (ischar(value) || isstring(value)) && isscalar(string(value)) && ...
        any(strcmpi(string(value), ["auto", "all"]));
    isCount = isnumeric(value) && isscalar(value) && isreal(value) && ...
        isfinite(value) && value >= 1 && value == fix(value);
    if ~(isText || isCount)
        error('patworks:regression:NumPredictorsToSample', ...
            'NumPredictorsToSample must be "auto", "all" or a positive integer.');
    end
end

function mustBeWholeOrInf(value)
    %mustBeWholeOrInf - An integer or Inf
    if ~(isinf(value) || value == fix(value))
        error('patworks:regression:NotInteger', 'The value must be an integer or Inf.');
    end
end

function value = sampleCountValue(value)
    if isnumeric(value)
        value = double(value);
    else
        value = lower(string(value));
    end
end

function count = sampleCountFor(value, p, automatic)
    if isnumeric(value)
        count = min(value, p);
    elseif value == "all"
        count = p;
    else
        count = automatic;
    end
end
