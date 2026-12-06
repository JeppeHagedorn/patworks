classdef SVMDA
    %SVMDA - Classify samples with support vector machines (linear or Gaussian)
    %   OBJ = patworks.classification.SVMDA(Kernel="rbf") creates an unfitted
    %   classifier; FITTED = fit(OBJ,X,LABELS) (or fit(OBJ,D) for SpectralData
    %   D with a class column) trains one support vector
    %   machine (C-SVM, SMO solver, Platt 1998) for every pair of classes,
    %   and [LABELS,SCORES] = predict(FITTED,XNEW) returns the class with
    %   most pairwise votes. Use it when class boundaries are not linear in
    %   the scores (Kernel="rbf") or classes are very unbalanced
    %   (ClassWeights="balanced"); use PLSDA for a simpler linear model with
    %   interpretable loadings, and SIMCA when a sample may belong to no class.
    %
    %   Options:
    %       Kernel        - "linear" (default) or "rbf" (Gaussian:
    %                       exp(-|x-z|²/(2*s²)) on standardized X)
    %       KernelScale   - width s of the Gaussian kernel: "auto" (default;
    %                       median heuristic, see Notes) or a positive number
    %       BoxConstraint - penalty C on margin violations (1); larger fits
    %                       the calibration set more tightly
    %       Scale         - autoscale variables before training (true)
    %       ClassWeights  - [] (equal), "balanced" (inverse class frequency)
    %                       or one positive weight per sorted class
    %       Tolerance     - SMO convergence tolerance (1e-3)
    %       MaxIterations - SMO iteration limit per class pair (100000)
    %       CacheSizeMB   - kernel cache memory (128)
    %       NJobs         - parallel workers over class pairs ("auto")
    %
    %   Properties (after fit):
    %       Classes           - sorted class labels
    %       ClassPairs        - pairs of class indices, one row per machine
    %       BinaryModels      - one struct per pair (support vectors, bias)
    %       PairwiseWeights, PairwiseIntercept - linear kernel only: p-by-pairs
    %                           weights in original units
    %       Converged, Convergence - solver status per pair
    %       XMean, XScale     - standardization used
    %       FittedKernelScale - Gaussian width used (rbf only; [] for linear)
    %
    %   Methods: [LABELS,SCORES] = predict(FITTED,X); decisionFunction (the
    %   SCORES); diagnostics (Votes, PairwiseMargins); score(X,LABELS,
    %   SampleWeights=W) (accuracy). Methods take SpectralData or a matrix;
    %   fit accepts Metadata=M and ignores it. With SpectralData D and no
    %   LABELS, fit and score take the labels from D.classLabels()
    %   (Samples.Class or ClassColumn), never from D.Y.
    %
    %   Notes:
    %       SCORES are votes plus a tie-break from the margins, not
    %       probabilities.
    %       KernelScale="auto" sets s = median(d)/sqrt(2), where d are the
    %       Euclidean distances between all pairs of training rows on the
    %       data the kernel sees (standardized when Scale=true); rows
    %       round(linspace(1,n,500)) are used when n > 500, zero distances
    %       are ignored if the median is zero, and s = 1 if all rows are
    %       equal. It is computed once in fit. Up to 0.18 the default was 1.
    %       Tune KernelScale by cross-validation around this value.
    %       Guide: docs/MODELS.md (classification).
    %       Standardize (option and property) is a deprecated alias of Scale; SVMDA keeps its default Scale=true (other models default to false).
    %
    %   Example:
    %       d = patworks.datasets.load("iris");
    %       model = fit(patworks.classification.SVMDA(Kernel="rbf"), d);  % labels: d.Samples.Class
    %       patworks.plot.confusion(model, d);
    %
    %   See also patworks.classification.PLSDA, patworks.classification.SIMCA,
    %   patworks.compose.MatlabEstimator, patworks.plot.confusion

    properties (SetAccess = private)
        Kernel = "linear"
        KernelScale = "auto"
        BoxConstraint = 1
        Scale = true
        Tolerance = 1e-3
        MaxIterations = 100000
        CacheSizeMB = 128
        ClassWeights = []
        NJobs = "auto"
        IsFitted = false
        NumFeaturesIn = 0
        NumFeaturesOut = 0
        NumSamples = 0
        Classes = []
        XMean = []
        XScale = []
        FittedKernelScale = []
        ClassPairs = []
        BinaryModels = {}
        PairwiseWeights = []
        PairwiseIntercept = []
        Convergence = {}
        Converged = false
        Execution = struct()
    end

    methods
        function obj = SVMDA(options)
            arguments
                options.Kernel {mustBeTextScalar,mustBeMember(options.Kernel,["linear","rbf"])} = "linear"
                options.KernelScale {mustBeKernelScale(options.KernelScale)} = "auto"
                options.BoxConstraint (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = 1
                options.Scale (1,1) {mustBeA(options.Scale,'logical')} = true
                options.Standardize (1,1) {mustBeA(options.Standardize,'logical')}   % deprecated alias of Scale
                options.Tolerance (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = 1e-3
                options.MaxIterations (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 100000
                options.CacheSizeMB (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = 128
                options.ClassWeights = []
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
            end
            options = patworks.internal.deprecatedOption(options, "Standardize", "Scale", "patworks.classification.SVMDA", true);
            weight = options.ClassWeights;
            isEmptyNumeric = isempty(weight) && isnumeric(weight);
            isPosVector = isnumeric(weight) && isreal(weight) && isvector(weight) && ...
                all(isfinite(weight) & weight > 0);
            isBalanced = (ischar(weight) || isstring(weight)) && ...
                isscalar(string(weight)) && string(weight) == "balanced";
            if ~(isEmptyNumeric || isPosVector || isBalanced)
                error('patworks:classification:ClassWeights', ...
                    'ClassWeights must be empty, positive class weights or balanced.');
            end

            obj.Kernel = string(options.Kernel);
            if isnumeric(options.KernelScale)
                obj.KernelScale = double(options.KernelScale);
            else
                obj.KernelScale = "auto";
            end
            obj.BoxConstraint = double(options.BoxConstraint);
            obj.Scale = options.Scale;
            obj.Tolerance = double(options.Tolerance);
            obj.MaxIterations = double(options.MaxIterations);
            obj.CacheSizeMB = double(options.CacheSizeMB);
            obj.ClassWeights = weight;
            obj.NJobs = options.NJobs;
        end

        function obj = fit(obj, X, y, options)
            %FIT - Train independent native binary SVMs on supplied rows
            arguments
                obj
                X {patworks.internal.mustBeDataInput}
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            y = patworks.internal.dataResponses(obj, X, y);
            [X, y] = patworks.internal.unwrapData(X, y);
            mustBeFinite(X);
            X = double(patworks.internal.matrix(X));
            [n, p] = size(X);
            [classes, codes] = patworks.classification.internal.nativeClassLabels(y, n);
            count = numel(classes);
            if count < 2
                error('patworks:classification:Classes', ...
                    'SVMDA needs at least two observed classes.');
            end

            weights = obj.ClassWeights;
            if isempty(weights)
                weights = ones(count, 1);
            elseif ischar(weights) || isstring(weights)
                weights = n ./ (count * accumarray(codes, 1, [count, 1]));
            elseif numel(weights) ~= count
                error('patworks:classification:ClassWeights', ...
                    'Supply one positive weight per observed class.');
            end
            weights = double(weights(:));

            obj.IsFitted = false;
            obj.NumFeaturesIn = p;
            obj.NumSamples = n;
            obj.Classes = classes;
            obj.NumFeaturesOut = count;
            obj.XMean = zeros(1, p);
            obj.XScale = ones(1, p);
            if obj.Scale
                obj.XMean = mean(X, 1);
                obj.XScale = std(X, 0, 1);
                obj.XScale(obj.XScale == 0) = 1;
            end
            standardized = (X - obj.XMean) ./ obj.XScale;
            obj.FittedKernelScale = [];
            if obj.Kernel == "rbf"
                if isnumeric(obj.KernelScale)
                    obj.FittedKernelScale = obj.KernelScale;
                else
                    obj.FittedKernelScale = medianKernelScale(standardized);
                end
            end

            pairs = nchoosek(1:count, 2);
            tasks = size(pairs, 1);
            execution = patworks.internal.parallelPlan(tasks, NJobs=obj.NJobs, ...
                WorkEstimate=tasks * numel(X) * n, TaskName="native SVM class pairs");
            settings = struct('Kernel', obj.Kernel, 'KernelScale', obj.FittedKernelScale, ...
                'Tolerance', obj.Tolerance, 'MaxIterations', obj.MaxIterations, ...
                'CacheSizeMB', obj.CacheSizeMB / (3 * execution.Concurrency));

            cost = obj.BoxConstraint * weights;
            if any(~isfinite(cost))
                error('patworks:classification:ClassWeights', ...
                    'Weighted box constraints must remain finite.');
            end

            results = patworks.internal.executeTasks( ...
                @(index) fitPair(standardized, codes, pairs(index, :), cost, settings), execution);
            obj.BinaryModels = results;
            obj.ClassPairs = pairs;
            obj.Execution = execution;
            obj.Convergence = cellfun(@(model) model.Convergence, results, UniformOutput=false);
            obj.Converged = all(cellfun(@(report) report.Converged, obj.Convergence));
            obj.PairwiseWeights = [];
            obj.PairwiseIntercept = [];
            if obj.Kernel == "linear"
                obj.PairwiseWeights = zeros(p, tasks);
                obj.PairwiseIntercept = zeros(1, tasks);
                for index = 1:tasks
                    weight = results{index}.WeightVector ./ obj.XScale.';
                    obj.PairwiseWeights(:, index) = weight;
                    obj.PairwiseIntercept(index) = results{index}.Bias - obj.XMean * weight;
                end
            end
            obj.IsFitted = true;
        end

        function [labels, scores] = predict(obj, X, options)
            %PREDICT - Return original labels and deterministic voting scores
            arguments
                obj
                X
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            X = patworks.internal.unwrapData(X);
            data = obj.diagnostics(X);
            scores = data.Scores;
            [~, index] = max(scores, [], 2);
            labels = obj.Classes(index);
        end

        function scores = decisionFunction(obj, X, options)
            %decisionFunction - Return class vote and bounded-margin scores
            arguments
                obj
                X
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            X = patworks.internal.unwrapData(X);
            data = obj.diagnostics(X);
            scores = data.Scores;
        end

        function data = diagnostics(obj, X)
            %DIAGNOSTICS - Return pairwise margins and class-voting evidence
            X = patworks.internal.unwrapData(X);
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted', 'Fit SVMDA before prediction.');
            end
            X = double(patworks.internal.matrix(X));
            if size(X, 2) ~= obj.NumFeaturesIn
                error('patworks:estimator:FeatureMismatch', 'Predictor width differs from fitted SVMDA.');
            end

            n = size(X, 1);
            pairCount = size(obj.ClassPairs, 1);
            if obj.Kernel == "linear"
                bias = cellfun(@(model) model.Bias, obj.BinaryModels).';
                margins = (X - obj.XMean) * obj.PairwiseWeights + bias;
            else
                standardized = (X - obj.XMean) ./ obj.XScale;
                margins = zeros(n, pairCount);
                for pair = 1:pairCount
                    model = obj.BinaryModels{pair};
                    numSV = max(1, numel(model.Coefficients));
                    batch = max(1, floor(obj.CacheSizeMB * 1024^2 / (24 * numSV)));
                    for first = 1:batch:n
                        rows = first:min(n, first + batch - 1);
                        kernel = patworks.classification.internal.svmKernel( ...
                            standardized(rows, :), model.SupportVectors, obj.Kernel, obj.FittedKernelScale);
                        margins(rows, pair) = kernel * model.Coefficients + model.Bias;
                    end
                end
            end

            if any(~isfinite(margins), 'all')
                error('patworks:classification:NumericalRange', ...
                    'Prediction exceeded numeric range; rescale predictors.');
            end

            votes = zeros(n, numel(obj.Classes));
            tie = zeros(size(votes));
            for pair = 1:pairCount
                first = obj.ClassPairs(pair, 1);
                second = obj.ClassPairs(pair, 2);
                values = margins(:, pair);
                bounded = values ./ (1 + abs(values));
                votes(:, first) = votes(:, first) + (values >= 0);
                votes(:, second) = votes(:, second) + (values < 0);
                tie(:, first) = tie(:, first) + bounded;
                tie(:, second) = tie(:, second) - bounded;
            end
            scores = votes + tie / (3 * max(1, pairCount));

            data = struct('Scores', scores, 'Votes', votes, 'PairwiseMargins', margins, ...
                'Classes', obj.Classes, 'ClassPairs', obj.ClassPairs, 'Converged', obj.Converged, ...
                'ScoreDefinition', "pair votes plus bounded margin tie-break; not probabilities");
        end

        function value = score(obj, X, y, options)
            %SCORE - Return weighted classification accuracy
            arguments
                obj
                X
                y = []
                options.SampleWeights = []
            end
            y = patworks.internal.dataResponses(obj, X, y);
            [X, y] = patworks.internal.unwrapData(X, y);
            if isempty(y)
                error('patworks:estimator:MissingResponses', 'Supply responses Y (or a SpectralData with responses).');
            end
            value = patworks.metrics.accuracy(y, obj.predict(X), SampleWeights=options.SampleWeights);
        end
    end

    properties (Dependent, Hidden, SetAccess = private)
        Standardize % deprecated: use Scale
    end

    methods
        function value = get.Standardize(obj)
            value = obj.Scale;
        end

        function obj = set.Standardize(obj, value)
            % Lets objects saved before the rename load their value.
            obj.Scale = value;
        end
    end
end

function model = fitPair(X, codes, pair, cost, settings)
    rows = codes == pair(1) | codes == pair(2);
    labels = ones(nnz(rows), 1);
    labels(codes(rows) == pair(2)) = -1;
    bounds = cost(codes(rows));
    model = patworks.classification.internal.svmBinaryFit(X(rows, :), labels, bounds, settings);
end

function scale = medianKernelScale(X)
    %medianKernelScale - Median pairwise row distance divided by sqrt(2)
    n = size(X, 1);
    maxRows = 500;
    if n > maxRows
        X = X(round(linspace(1, n, maxRows)), :);
        n = maxRows;
    end
    X = X - mean(X, 1);
    squares = sum(X.^2, 2);
    sums = squares + squares.';
    distance = sums - 2 * (X * X.');
    distance(distance <= 16 * size(X, 2) * eps(sums)) = 0;
    upper = triu(true(n), 1);
    distance = sqrt(distance(upper));
    middle = median(distance);
    if ~(middle > 0)
        middle = median(distance(distance > 0));
    end
    if isempty(middle) || ~(middle > 0) || ~isfinite(middle)
        middle = sqrt(2);
    end
    scale = middle / sqrt(2);
end

function mustBeKernelScale(value)
    %mustBeKernelScale - Accept "auto" or one positive finite number
    isAuto = (ischar(value) || isstring(value)) && isscalar(string(value)) && ...
        strcmpi(string(value), "auto");
    isWidth = isnumeric(value) && isscalar(value) && isreal(value) && ...
        isfinite(value) && value > 0;
    if ~(isAuto || isWidth)
        error('patworks:classification:KernelScale', ...
            'KernelScale must be "auto" or a positive finite number.');
    end
end
