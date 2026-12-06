classdef GradientBoosting < patworks.classification.internal.NativeClassifierBase
    %GradientBoosting - Classify by a sum of small trees fitted to the deviance (boosting)
    %   OBJ = patworks.classification.GradientBoosting(NumTrees=T) creates an
    %   unfitted gradient boosting classifier; FITTED = fit(OBJ,X,LABELS)
    %   (or fit(OBJ,D) for SpectralData D with a class column) starts from
    %   the class proportions and adds T stages of shallow regression
    %   trees, each fitted to the gradient of the multinomial deviance
    %   (indicator of the class minus its current probability) and shrunk
    %   by LearningRate (Friedman 2001); predict(FITTED,XNEW) returns the
    %   class with the largest probability. Use it for nonlinear class
    %   boundaries and interactions on a moderate number of variables
    %   (process data, selected bands, PCA/PLS scores) when you can tune it
    %   (NumTrees with LearningRate, MaxDepth) by cross-validation; it is
    %   often more accurate than RandomForest but overfits if untuned and
    %   has no out-of-bag error. Use PLSDA for full spectra and
    %   interpretable loadings, SIMCA when a sample may belong to no class.
    %
    %   Options:
    %       NumTrees              - number of boosting stages (100); a stage
    %                               is one tree for two classes and one
    %                               tree per class for three or more
    %       LearningRate          - shrinkage nu of every tree (0.1); smaller
    %                               needs more stages and generalises better
    %       MaxDepth              - depth of each tree (3; 1 = stumps,
    %                               additive model)
    %       MinLeafSize           - fewest rows in a leaf (1)
    %       MaxNumSplits          - most splits per tree (Inf)
    %       NumPredictorsToSample - variables tried at each split: "all"
    %                               (default) or a positive integer
    %       Subsample             - share of rows drawn without replacement
    %                               for each stage (1; < 1 is stochastic
    %                               gradient boosting, Friedman 2002)
    %       NumBins               - candidate split points per variable (256;
    %                               Inf = exact CART)
    %       ValidationFraction    - share of each class held out for early
    %                               stopping (0 = off)
    %       NumIterationsNoChange - stop when the validation loss has not
    %                               improved for this many stages (10)
    %       Seed                  - seed of the random streams (2300)
    %
    %   Properties (after fit):
    %       Classes            - sorted class labels
    %       Trees              - NumTreesFitted-by-C cell of fitted trees
    %                            (row = stage; C = 1 for two classes, else
    %                            one column per class; leaf values are
    %                            already multiplied by LearningRate)
    %       InitialScores      - 1-by-K scores before the first tree:
    %                            log(prior) minus the mean of log(prior)
    %                            over the classes (they sum to zero)
    %       NumTreesFitted     - stages kept (the best stage with early
    %                            stopping)
    %       TrainLoss          - mean of -log(probability of the true class)
    %                            on the rows used for fitting after each
    %                            stage (cross-entropy; half the mean
    %                            deviance)
    %       ValidationLoss     - same on the held-out rows (early stopping)
    %       ValidationRows     - held-out rows (logical, n-by-1)
    %       ImpurityImportance - 1-by-p squared-error decrease of the
    %                            gradient fits per variable, summed over
    %                            the kept trees (before shrinkage)
    %       BinEdges           - candidate split points of each variable
    %                            (see NumBins): one column per variable,
    %                            padded with Inf
    %
    %   Methods: predict (labels); predictProba (n-by-K probabilities, one
    %   column per class in Classes order); decisionFunction (n-by-K class
    %   scores whose softmax is predictProba; for two classes -F/2 and F/2
    %   with F the log-odds of the second class); predictStages(FITTED,X)
    %   (n-by-K-by-NumTreesFitted probabilities after 1, 2, ... stages, to
    %   choose NumTrees); score(X,LABELS,SampleWeights=W) (accuracy).
    %   Methods take SpectralData or a matrix; fit, predict, predictProba
    %   and decisionFunction take Metadata=M from a pipeline and ignore it.
    %   With SpectralData D and no LABELS, fit and score take the labels
    %   from D.classLabels().
    %
    %   Notes:
    %       Algorithm (Friedman 2001, Algorithm 6, K-class TreeBoost): with
    %       p = softmax of the current scores, the tree of class k is a
    %       least-squares tree on r = y_k - p_k (y_k the 0/1 class
    %       indicator), and each leaf gets the one-step Newton value
    %       ((K-1)/K)*sum(r)/sum(|r|.*(1-|r|)) over the rows of the stage in
    %       that leaf, times LearningRate. The K trees of a stage use the
    %       same p. The scores start at InitialScores, so the first p are
    %       the class proportions of the fitting rows (the paper starts at
    %       zero). Two classes fit one tree per stage to r = y_2 - p_2
    %       with leaf value sum(r)/sum(p_2.*(1-p_2)) on the log-odds F of
    %       the second class (his Algorithm 5 with F doubled; the same
    %       model as two mirrored trees). A leaf whose denominator is below
    %       1e-150 (every probability at 0 or 1) gets the value 0.
    %       TrainLoss need not decrease at every stage: the leaf value is
    %       one Newton step, not a line search. Probabilities are clipped
    %       at eps in the logarithm of the losses.
    %       Random draws (the validation rows, then the rows and split
    %       variables of stage m) come from substreams 1 and m+1 of an
    %       mrg32k3a stream seeded with Seed; the trees of one stage share
    %       its rows. The global random state is not used. Boosting is
    %       sequential, so there is no NJobs.
    %       Early stopping keeps the stage with the lowest validation loss.
    %       Every class keeps at least one fitting row: round(fraction*n_k)
    %       rows of class k are held out when that is fewer than n_k. The
    %       held-out rows are not used to fit any tree, but the result is
    %       still a calibration estimate: validate on a test set.
    %       Ties of the largest probability go to the first class in
    %       Classes order. Probabilities of a boosted model tend towards 0
    %       and 1 as stages are added; check them on test samples before
    %       using them as risks.
    %       References: Friedman (2001) Greedy function approximation: a
    %       gradient boosting machine, Ann. Stat. 29, 1189-1232; Friedman
    %       (2002) Stochastic gradient boosting, Comput. Stat. Data Anal.
    %       38, 367-378.
    %       Guide: docs/MODELS.md (tree ensembles).
    %
    %   Example:
    %       d = patworks.datasets.load("iris");
    %       model = fit(patworks.classification.GradientBoosting(NumTrees=30, MaxDepth=2), d);
    %       fprintf("Cross-entropy %.3f after %d stages\n", model.TrainLoss(end), model.NumTreesFitted);
    %       patworks.plot.confusion(model, d);
    %
    %   See also patworks.classification.RandomForest,
    %   patworks.regression.GradientBoosting, patworks.classification.PLSDA,
    %   patworks.modelSelection.gridSearch

    properties (SetAccess = private)
        NumTrees = 100 % Number of boosting stages
        LearningRate = 0.1 % Shrinkage of every tree
        MaxDepth = 3 % Depth of each tree
        MinLeafSize = 1 % Fewest rows per leaf
        MaxNumSplits = Inf % Most splits per tree
        NumPredictorsToSample = "all" % Variables tried per split
        Subsample = 1 % Share of rows per stage
        NumBins = 256 % Candidate split points per variable
        ValidationFraction = 0 % Share of each class held out for early stopping
        NumIterationsNoChange = 10 % Patience of early stopping
        Seed = 2300 % Seed of the random streams
        Trees = {} % Fitted trees (stages by trees per stage), leaf values times LearningRate
        InitialScores = [] % Centred log class proportions of the fitting rows
        NumTreesFitted = 0 % Stages kept
        TrainLoss = [] % Training cross-entropy per stage
        ValidationLoss = [] % Validation cross-entropy per stage
        ValidationRows = [] % Held-out rows for early stopping
        ImpurityImportance = [] % Squared-error decrease per variable, kept trees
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

        function obj = fit(obj, X, y, options)
            %FIT - Add trees fitted to the deviance gradient, stage by stage
            arguments
                obj
                X {patworks.internal.mustBeDataInput}
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            [obj, X, codes] = obj.beginFit(X, y);
            [n, p] = size(X);
            numClasses = numel(obj.Classes);
            if numClasses < 2
                error('patworks:classification:TooFewClasses', 'The calibration rows need at least two classes.');
            end
            validation = false(n, 1);
            if obj.ValidationFraction > 0
                % Stratified: every class keeps at least one fitting row.
                stream = patworks.internal.mcStreams(obj.Seed, 1);
                for k = 1:numClasses
                    members = find(codes == k);
                    held = round(obj.ValidationFraction * numel(members));
                    if held > 0 && held < numel(members)
                        validation(members(randperm(stream, numel(members), held))) = true;
                    end
                end
                if ~any(validation)
                    error('patworks:classification:ValidationFraction', ...
                        'ValidationFraction must hold out at least one row of a class and leave it one.');
                end
            end
            hasValidation = any(validation);
            fitting = find(~validation);
            fitX = X(fitting, :);
            fitCodes = codes(fitting);
            validationX = X(validation, :);
            validationCodes = codes(validation);
            m = numel(fitting);
            if isnumeric(obj.NumPredictorsToSample)
                mtry = min(obj.NumPredictorsToSample, p);
            else
                mtry = p;
            end
            [binCodes, cuts] = patworks.internal.trees.binPredictors(fitX, obj.NumBins);
            settings = struct('Criterion', "mse", 'NumClasses', 1, ...
                'MinLeafSize', obj.MinLeafSize, 'MaxDepth', obj.MaxDepth, ...
                'MaxNumSplits', obj.MaxNumSplits, 'NumPredictorsToSample', mtry);
            indicator = double(fitCodes == 1:numClasses);
            logPrior = log(sum(indicator, 1) / m);
            initial = logPrior - mean(logPrior);
            if numClasses == 2
                % One tree per stage on the log-odds of the second class.
                modelled = 2;
                newton = 1;
                current = repmat(initial(2) - initial(1), m, 1);
            else
                modelled = 1:numClasses;
                newton = (numClasses - 1) / numClasses;
                current = repmat(initial, m, 1);
            end
            perStage = numel(modelled);
            currentValidation = repmat(current(1, :), nnz(validation), 1);
            draw = max(1, min(m, round(obj.Subsample * m)));
            trees = cell(obj.NumTrees, perStage);
            trainLoss = zeros(1, obj.NumTrees);
            validationLoss = zeros(1, 0);
            best = Inf;
            bestStage = 0;
            sinceBest = 0;
            stages = 0;
            probabilities = scoreProbabilities(current);
            for stage = 1:obj.NumTrees
                stream = patworks.internal.mcStreams(obj.Seed, stage + 1);
                if draw < m
                    drawn = sort(randperm(stream, m, draw)).';
                else
                    drawn = (1:m).';
                end
                for t = 1:perStage
                    residual = indicator(:, modelled(t)) - probabilities(:, modelled(t));
                    tree = patworks.internal.trees.growTree(binCodes(drawn, :), residual(drawn), ...
                        cuts, settings, stream);
                    [~, leaf] = patworks.internal.trees.predictTree(tree, fitX);
                    numNodes = numel(tree.Variable);
                    magnitude = abs(residual(drawn));
                    numerator = accumarray(leaf(drawn), residual(drawn), [numNodes, 1]);
                    denominator = accumarray(leaf(drawn), magnitude .* (1 - magnitude), [numNodes, 1]);
                    leafValue = zeros(numNodes, 1);
                    solvable = denominator > 1e-150;
                    leafValue(solvable) = newton * numerator(solvable) ./ denominator(solvable);
                    tree.Value = obj.LearningRate * leafValue;
                    trees{stage, t} = tree;
                    current(:, t) = current(:, t) + tree.Value(leaf);
                    if hasValidation
                        currentValidation(:, t) = currentValidation(:, t) + ...
                            patworks.internal.trees.predictTree(tree, validationX);
                    end
                end
                probabilities = scoreProbabilities(current);
                trainLoss(stage) = crossEntropy(probabilities, fitCodes);
                stages = stage;
                if hasValidation
                    loss = crossEntropy(scoreProbabilities(currentValidation), validationCodes);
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
            if hasValidation
                kept = max(bestStage, 1);
            end
            importance = zeros(1, p);
            for stage = 1:kept
                for t = 1:perStage
                    tree = trees{stage, t};
                    splits = tree.Variable > 0;
                    importance = importance + accumarray(reshape(tree.Variable(splits), [], 1), ...
                        reshape(tree.Gain(splits), [], 1), [p, 1]).';   % a tree without splits adds nothing
                end
            end
            obj.Trees = trees(1:kept, :);
            obj.InitialScores = initial;
            obj.NumTreesFitted = kept;
            obj.TrainLoss = trainLoss(1:stages);
            obj.ValidationLoss = validationLoss;
            obj.ValidationRows = validation;
            obj.ImpurityImportance = importance;
            obj.BinEdges = cuts;
            obj.IsFitted = true;
        end

        function scores = decisionFunction(obj, X, options)
            %decisionFunction - Class scores whose softmax is predictProba
            arguments
                obj
                X {patworks.internal.mustBeDataInput}
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            scores = classScores(obj.rawScores(obj.predictorMatrix(X)));
        end

        function probabilities = predictStages(obj, X)
            %predictStages - Class probabilities after 1, 2, ... NumTreesFitted stages
            X = obj.predictorMatrix(X);
            numStages = size(obj.Trees, 1);
            probabilities = zeros(size(X, 1), numel(obj.Classes), numStages);
            current = obj.initialRawScores(size(X, 1));
            for stage = 1:numStages
                current = obj.addStage(current, X, stage);
                probabilities(:, :, stage) = scoreProbabilities(current);
            end
        end
    end

    methods (Access = protected)
        function probabilities = classProbabilities(obj, X)
            probabilities = scoreProbabilities(obj.rawScores(X));
        end
    end

    methods (Access = private)
        function current = rawScores(obj, X)
            % Initial scores plus all kept trees: one column of log-odds for
            % two classes, else one column per class.
            current = obj.initialRawScores(size(X, 1));
            for stage = 1:size(obj.Trees, 1)
                current = obj.addStage(current, X, stage);
            end
        end

        function current = initialRawScores(obj, numRows)
            if numel(obj.Classes) == 2
                current = repmat(obj.InitialScores(2) - obj.InitialScores(1), numRows, 1);
            else
                current = repmat(obj.InitialScores, numRows, 1);
            end
        end

        function current = addStage(obj, current, X, stage)
            for t = 1:size(obj.Trees, 2)
                tree = obj.Trees{stage, t};
                current(:, t) = current(:, t) + patworks.internal.trees.predictTree(tree, X);
            end
        end
    end
end

function scores = classScores(current)
    %classScores - One score per class; log-odds F becomes [-F/2, F/2]
    if size(current, 2) == 1
        scores = [-current / 2, current / 2];
    else
        scores = current;
    end
end

function probabilities = scoreProbabilities(current)
    %scoreProbabilities - Softmax of the class scores, one column per class
    probabilities = patworks.internal.nn.softmaxRows(classScores(current));
end

function loss = crossEntropy(probabilities, codes)
    %crossEntropy - Mean of -log(probability of the true class), clipped at eps
    numRows = numel(codes);
    picked = probabilities((codes - 1) * numRows + (1:numRows).');
    loss = -mean(log(max(picked, eps)));
end

function mustBeSampleCount(value)
    %mustBeSampleCount - "all" or a positive integer
    isText = (ischar(value) || isstring(value)) && isscalar(string(value)) && ...
        strcmpi(string(value), "all");
    isCount = isnumeric(value) && isscalar(value) && isreal(value) && ...
        isfinite(value) && value >= 1 && value == fix(value);
    if ~(isText || isCount)
        error('patworks:classification:NumPredictorsToSample', ...
            'NumPredictorsToSample must be "all" or a positive integer.');
    end
end

function mustBeWholeOrInf(value)
    %mustBeWholeOrInf - An integer or Inf
    if ~(isinf(value) || value == fix(value))
        error('patworks:classification:NotInteger', 'The value must be an integer or Inf.');
    end
end
