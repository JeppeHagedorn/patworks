classdef RandomForest < patworks.classification.internal.NativeClassifierBase
    %RandomForest - Classify by the votes of many randomized trees (random forest)
    %   OBJ = patworks.classification.RandomForest(NumTrees=T) creates an
    %   unfitted random forest classifier; FITTED = fit(OBJ,X,LABELS) (or
    %   fit(OBJ,D) for SpectralData D with a class column) grows T
    %   classification trees, each on a bootstrap sample of the calibration
    %   rows and trying a random subset of variables at every split
    %   (Breiman 2001); predict(FITTED,XNEW) returns the class with the
    %   largest mean tree probability. Use it for nonlinear class boundaries
    %   on a moderate number of variables (process data, selected bands,
    %   PCA/PLS scores), with the out-of-bag error and variable importances
    %   it gives for free. Use PLSDA for full spectra and interpretable
    %   loadings, SVMDA for smooth boundaries, SIMCA when a sample may
    %   belong to no class.
    %
    %   Options:
    %       NumTrees              - number of trees (100)
    %       NumPredictorsToSample - variables tried at each split: "auto"
    %                               (default, max(1,floor(sqrt(p)))), "all"
    %                               (bagging) or a positive integer
    %       SplitCriterion        - "gini" (default) or "entropy"
    %       MinLeafSize           - fewest calibration rows in a leaf (1)
    %       MaxDepth              - deepest split level (Inf)
    %       MaxNumSplits          - most splits per tree (Inf)
    %       NumBins               - candidate split points per variable
    %                               (256); Inf tries every midpoint (exact)
    %       Bootstrap             - draw n rows with replacement per tree (true)
    %       PermutationImportance - also compute OOB permutation importance
    %                               (false)
    %       Seed                  - seed of the random streams (2300)
    %       NJobs                 - parallel workers over trees ("auto")
    %
    %   Properties (after fit):
    %       Classes            - sorted class labels
    %       Trees              - T-by-1 cell of tree structs; Value holds
    %                            the class proportions of each leaf
    %       InBag              - n-by-T bootstrap counts (uint16)
    %       OOBProbabilities   - n-by-K mean probabilities of the trees that
    %                            left the row out of their bootstrap sample
    %                            (NaN if none did)
    %       OOBClassIndex      - n-by-1 index into Classes of the OOB class
    %                            (NaN if no OOB tree)
    %       OOBError           - misclassification rate of OOBClassIndex
    %       ImpurityImportance - 1-by-p mean decrease of rows times Gini
    %                            (or entropy) per variable, per tree
    %       OOBPermutationImportance - 1-by-p mean increase of the trees'
    %                            OOB misclassification rate when the
    %                            variable is permuted
    %       BinEdges, NumPredictorsSampled, Execution
    %
    %   Methods: predict (labels), predictProba (mean tree class
    %   proportions, soft voting), score(X,LABELS,SampleWeights=W)
    %   (accuracy). Methods take SpectralData or a matrix; fit and predict
    %   take Metadata=M from a pipeline and ignore it. With SpectralData D
    %   and no LABELS, fit and score take the labels from D.classLabels().
    %
    %   Notes:
    %       Tree t uses substream t of an mrg32k3a stream seeded with Seed,
    %       so results depend on Seed only, not on NJobs or the global
    %       random state.
    %       Ties of the largest probability go to the first class in
    %       Classes order.
    %       Split search is vectorised over the sampled variables with
    %       binned class histograms (cost O(rows*mtry) per node); see
    %       patworks.regression.RandomForest.
    %       Reference: Breiman (2001) Random forests, Mach. Learn. 45, 5-32.
    %       Guide: docs/MODELS.md (tree ensembles).
    %
    %   Example:
    %       d = patworks.datasets.load("iris");
    %       model = fit(patworks.classification.RandomForest(NumTrees=50, NJobs=1), d);
    %       fprintf("OOB error %.3f\n", model.OOBError);
    %       patworks.plot.confusion(model, d);
    %
    %   See also patworks.regression.RandomForest, patworks.classification.PLSDA,
    %   patworks.classification.SVMDA, patworks.classification.KNN

    properties (SetAccess = private)
        NumTrees = 100 % Number of trees
        NumPredictorsToSample = "auto" % Variables tried per split
        SplitCriterion = "gini" % "gini" or "entropy"
        MinLeafSize = 1 % Fewest rows per leaf
        MaxDepth = Inf % Deepest split level
        MaxNumSplits = Inf % Most splits per tree
        NumBins = 256 % Candidate split points per variable
        Bootstrap = true % Bootstrap rows per tree
        PermutationImportance = false % Compute OOB permutation importance
        Seed = 2300 % Seed of the per-tree substreams
        NJobs = "auto" % Parallel workers over trees
        Trees = {} % Fitted trees
        InBag = zeros(0, 0, 'uint16') % Bootstrap counts, rows by trees
        OOBProbabilities = [] % Out-of-bag class probabilities
        OOBClassIndex = [] % Out-of-bag class index
        OOBError = NaN % Out-of-bag misclassification rate
        ImpurityImportance = [] % Mean impurity decrease per variable
        OOBPermutationImportance = [] % Mean OOB error increase per permuted variable
        BinEdges = [] % Candidate split points, bins-1 by variables
        NumPredictorsSampled = 0 % mtry used
        Execution = struct() % Parallel plan of fit
    end

    methods
        function obj = RandomForest(options)
            arguments
                options.NumTrees (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 100
                options.NumPredictorsToSample {mustBeSampleCount(options.NumPredictorsToSample)} = "auto"
                options.SplitCriterion {mustBeTextScalar,mustBeMember(options.SplitCriterion,["gini","entropy"])} = "gini"
                options.MinLeafSize (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 1
                options.MaxDepth (1,1) {mustBeNumeric,mustBeReal,mustBeNonnegative,mustBeWholeOrInf(options.MaxDepth)} = Inf
                options.MaxNumSplits (1,1) {mustBeNumeric,mustBeReal,mustBeNonnegative,mustBeWholeOrInf(options.MaxNumSplits)} = Inf
                options.NumBins (1,1) {mustBeNumeric,mustBeReal,mustBeGreaterThanOrEqual(options.NumBins,2),mustBeWholeOrInf(options.NumBins)} = 256
                options.Bootstrap (1,1) {mustBeA(options.Bootstrap,'logical')} = true
                options.PermutationImportance (1,1) {mustBeA(options.PermutationImportance,'logical')} = false
                options.Seed (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative,mustBeLessThanOrEqual(options.Seed,4294967295)} = 2300
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
            end
            obj.NumTrees = double(options.NumTrees);
            if isnumeric(options.NumPredictorsToSample)
                obj.NumPredictorsToSample = double(options.NumPredictorsToSample);
            else
                obj.NumPredictorsToSample = lower(string(options.NumPredictorsToSample));
            end
            obj.SplitCriterion = string(options.SplitCriterion);
            obj.MinLeafSize = double(options.MinLeafSize);
            obj.MaxDepth = double(options.MaxDepth);
            obj.MaxNumSplits = double(options.MaxNumSplits);
            obj.NumBins = double(options.NumBins);
            obj.Bootstrap = options.Bootstrap;
            obj.PermutationImportance = options.PermutationImportance;
            obj.Seed = double(options.Seed);
            obj.NJobs = options.NJobs;
        end

        function obj = fit(obj, X, y, options)
            %FIT - Grow the forest on the calibration rows
            arguments
                obj
                X {patworks.internal.mustBeDataInput}
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            [obj, X, codes] = obj.beginFit(X, y);
            [n, p] = size(X);
            classes = numel(obj.Classes);
            if isnumeric(obj.NumPredictorsToSample)
                mtry = min(obj.NumPredictorsToSample, p);
            elseif obj.NumPredictorsToSample == "all"
                mtry = p;
            else
                mtry = max(1, floor(sqrt(p)));
            end
            [binCodes, cuts] = patworks.internal.trees.binPredictors(X, obj.NumBins);
            settings = struct('Criterion', obj.SplitCriterion, 'NumClasses', classes, ...
                'MinLeafSize', obj.MinLeafSize, 'MaxDepth', obj.MaxDepth, ...
                'MaxNumSplits', obj.MaxNumSplits, 'NumPredictorsToSample', mtry);
            plan = struct('NumTrees', obj.NumTrees, 'Seed', obj.Seed, 'NJobs', obj.NJobs, ...
                'Bootstrap', obj.Bootstrap, 'PermutationImportance', obj.PermutationImportance);
            [forest, obj.Execution] = patworks.internal.trees.fitForest(X, binCodes, codes, cuts, settings, plan);

            obj.Trees = {forest.Tree}.';
            obj.InBag = [forest.InBag];
            sums = zeros(n, classes);
            counted = zeros(n, 1);
            for t = 1:numel(forest)
                values = forest(t).OOBValues;
                rows = ~isnan(values(:, 1));
                sums(rows, :) = sums(rows, :) + values(rows, :);
                counted = counted + rows;
            end
            obj.OOBProbabilities = sums ./ counted;
            obj.OOBProbabilities(counted == 0, :) = NaN;
            [~, index] = max(sums, [], 2);
            index(counted == 0) = NaN;
            obj.OOBClassIndex = index;
            valid = counted > 0;
            obj.OOBError = NaN;
            if any(valid)
                obj.OOBError = mean(index(valid) ~= codes(valid));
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
            obj.IsFitted = true;
        end
    end

    methods (Access = protected)
        function probabilities = classProbabilities(obj, X)
            probabilities = zeros(size(X, 1), numel(obj.Classes));
            for t = 1:numel(obj.Trees)
                probabilities = probabilities + patworks.internal.trees.predictTree(obj.Trees{t}, X);
            end
            probabilities = probabilities / numel(obj.Trees);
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
        error('patworks:classification:NumPredictorsToSample', ...
            'NumPredictorsToSample must be "auto", "all" or a positive integer.');
    end
end

function mustBeWholeOrInf(value)
    %mustBeWholeOrInf - An integer or Inf
    if ~(isinf(value) || value == fix(value))
        error('patworks:classification:NotInteger', 'The value must be an integer or Inf.');
    end
end
