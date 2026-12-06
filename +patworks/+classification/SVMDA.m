classdef SVMDA
    %SVMDA - Classify samples with support vector machines (C-SVM or nu-SVM)
    %   OBJ = patworks.classification.SVMDA(Kernel="rbf") creates an unfitted
    %   classifier; FITTED = fit(OBJ,X,LABELS) (or fit(OBJ,D) for SpectralData
    %   D with a class column) trains one support vector machine for every
    %   pair of classes, and [LABELS,SCORES] = predict(FITTED,XNEW) returns
    %   the class with most pairwise votes. Use it when class boundaries are
    %   not linear in the scores (Kernel="rbf") or classes are very
    %   unbalanced (ClassWeights="balanced"); use PLSDA for a simpler linear
    %   model with interpretable loadings, and SIMCA when a sample may belong
    %   to no class. Probability=true adds calibrated class probabilities
    %   (predictProba).
    %
    %   Options:
    %       Type          - "c" (default; C-SVM, penalty BoxConstraint) or
    %                       "nu" (nu-SVM: Nu bounds the fractions of margin
    %                       errors and support vectors)
    %       Nu            - nu in (0,1] for Type="nu" (0.5); at most
    %                       2*min(n1,n2)/(n1+n2) for every class pair
    %       Kernel        - "linear" (default), "rbf" (Gaussian:
    %                       exp(-|x-z|²/(2*s²))), "polynomial"
    %                       ((x'z/s² + Coef0)^Degree) or "sigmoid"
    %                       (tanh(x'z/s² + Coef0)), on standardized X
    %       KernelScale   - s: "auto" (default; median heuristic, see Notes)
    %                       or a positive number; not used by "linear"
    %       Degree        - polynomial degree (3)
    %       Coef0         - constant term of the polynomial and sigmoid
    %                       kernels (1)
    %       BoxConstraint - penalty C on margin violations (1), Type="c";
    %                       larger fits the calibration set more tightly
    %       Scale         - autoscale variables before training (true)
    %       ClassWeights  - [] (equal), "balanced" (inverse class frequency)
    %                       or one positive weight per sorted class; Type="c"
    %       Probability   - also fit Platt sigmoids by internal 5-fold CV so
    %                       that predictProba works (false)
    %       Seed          - seed of the internal CV folds of Probability (2300)
    %       Solver        - "auto" (default: "platt" for Type="c", "wss2" for
    %                       "nu"), "platt" (Platt 1998 SMO, the solver of
    %                       earlier releases) or "wss2" (second-order working
    %                       set selection, Fan, Chen & Lin 2005)
    %       Tolerance     - SMO convergence tolerance (1e-3)
    %       MaxIterations - SMO iteration limit per class pair (100000)
    %       CacheSizeMB   - kernel cache memory (128)
    %       NJobs         - parallel workers over class pairs ("auto")
    %
    %   Properties (after fit):
    %       Classes           - sorted class labels
    %       ClassPairs        - pairs of class indices, one row per machine
    %       BinaryModels      - one struct per pair (support vectors,
    %                           coefficients alpha*y, bias, Convergence)
    %       PairwiseWeights, PairwiseIntercept - linear kernel only: p-by-pairs
    %                           weights in original units
    %       ProbabilityA, ProbabilityB - Platt sigmoid per pair
    %                           (Probability=true; [] otherwise)
    %       Converged, Convergence - solver status per pair
    %       XMean, XScale     - standardization used
    %       FittedKernelScale - kernel scale used ([] for linear)
    %
    %   Methods: [LABELS,SCORES] = predict(FITTED,X); decisionFunction (the
    %   SCORES); predictProba (n-by-classes probabilities, Probability=true
    %   only); diagnostics (Votes, PairwiseMargins, Probabilities);
    %   score(X,LABELS,SampleWeights=W) (accuracy). Methods take SpectralData
    %   or a matrix; fit, predict, predictProba and decisionFunction accept
    %   Metadata=M and ignore it. With SpectralData D and no LABELS, fit and
    %   score take the labels from D.classLabels() (Samples.Class or
    %   ClassColumn), never from D.Y.
    %
    %   Notes:
    %       SCORES are votes plus a tie-break from the margins, not
    %       probabilities; predict uses the votes also when Probability=true,
    %       so it can rarely differ from the most probable class.
    %       KernelScale="auto" sets s = median(d)/sqrt(2), where d are the
    %       Euclidean distances between all pairs of training rows on the
    %       data the kernel sees (standardized when Scale=true); rows
    %       round(linspace(1,n,500)) are used when n > 500, zero distances
    %       are ignored if the median is zero, and s = 1 if all rows are
    %       equal. It is computed once in fit. Up to 0.18 the default was 1.
    %       For standardized data s² is close to the number of variables,
    %       so x'z/s² of the polynomial and sigmoid kernels is close to a
    %       correlation (LIBSVM's default gamma = 1/p).
    %       Tune KernelScale and BoxConstraint (or Nu) by cross-validation:
    %       gridSearch with parameterGrid(struct('KernelScale', s*2.^(-3:3),
    %       'BoxConstraint', 10.^(-1:3))) is a sensible start.
    %       Type="c" with the default Solver gives the same results as
    %       earlier releases. nu-SVM uses no BoxConstraint or ClassWeights;
    %       its solution is rescaled to the C-SVM form (Chang & Lin 2011).
    %       Probability: Platt (1999) sigmoids fitted to stratified 5-fold
    %       CV decision values with the Newton method of Lin, Lin & Weng
    %       (2007, Machine Learning 68:267), combined over class pairs by
    %       pairwise coupling (Wu, Lin & Weng 2004, JMLR 5:975, method 2).
    %       It fits every pair five more times.
    %       The polynomial kernel with Coef0 >= 0 is positive semidefinite;
    %       the sigmoid kernel is not, and the solvers then return a local
    %       solution.
    %       References: Platt (1998) MSR-TR-98-14; Schölkopf et al. (2000)
    %       Neural Computation 12:1207; Fan, Chen & Lin (2005) JMLR 6:1889;
    %       Chang & Lin (2011) ACM TIST 2:27. Guide: docs/MODELS.md.
    %       Standardize (option and property) is a deprecated alias of Scale; SVMDA keeps its default Scale=true (other models default to false).
    %
    %   Example:
    %       d = patworks.datasets.load("iris");
    %       model = fit(patworks.classification.SVMDA(Kernel="rbf", Probability=true, NJobs=1), d);
    %       p = predictProba(model, d);
    %       fprintf("Mean probability of the predicted class %.2f\n", mean(max(p, [], 2)));
    %       patworks.plot.confusion(model, d);
    %
    %   See also patworks.classification.PLSDA, patworks.classification.SIMCA,
    %   patworks.regression.SVR, patworks.outliers.OneClassSVM,
    %   patworks.plot.confusion

    properties (SetAccess = private)
        Type = "c"
        Nu = 0.5
        Kernel = "linear"
        KernelScale = "auto"
        Degree = 3
        Coef0 = 1
        BoxConstraint = 1
        Scale = true
        Tolerance = 1e-3
        MaxIterations = 100000
        CacheSizeMB = 128
        ClassWeights = []
        Probability = false
        Seed = 2300
        Solver = "auto"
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
        ProbabilityA = []
        ProbabilityB = []
        Convergence = {}
        Converged = false
        Execution = struct()
    end

    methods
        function obj = SVMDA(options)
            arguments
                options.Type {mustBeTextScalar,mustBeMember(options.Type,["c","nu"])} = "c"
                options.Nu (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive,mustBeLessThanOrEqual(options.Nu,1)} = 0.5
                options.Kernel {mustBeTextScalar,mustBeMember(options.Kernel,["linear","rbf","polynomial","sigmoid"])} = "linear"
                options.KernelScale {mustBeKernelScale(options.KernelScale)} = "auto"
                options.Degree (1,1) {mustBeNumeric,mustBeReal,mustBeInteger,mustBePositive} = 3
                options.Coef0 (1,1) {mustBeNumeric,mustBeReal,mustBeFinite} = 1
                options.BoxConstraint (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = 1
                options.Scale (1,1) {mustBeA(options.Scale,'logical')} = true
                options.Standardize (1,1) {mustBeA(options.Standardize,'logical')}   % deprecated alias of Scale
                options.Tolerance (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = 1e-3
                options.MaxIterations (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 100000
                options.CacheSizeMB (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = 128
                options.ClassWeights = []
                options.Probability (1,1) {mustBeA(options.Probability,'logical')} = false
                options.Seed (1,1) {mustBeNumeric,mustBeReal,mustBeInteger,mustBeNonnegative,mustBeLessThanOrEqual(options.Seed,4294967295)} = 2300
                options.Solver {mustBeTextScalar,mustBeMember(options.Solver,["auto","platt","wss2"])} = "auto"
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
            if string(options.Type) == "nu" && ~isEmptyNumeric
                error('patworks:classification:ClassWeights', ...
                    'ClassWeights apply to Type="c" only; nu-SVM has no per-class penalty.');
            end
            if string(options.Type) == "nu" && string(options.Solver) == "platt"
                error('patworks:classification:Solver', ...
                    'Type="nu" needs Solver="wss2" (or "auto").');
            end

            obj.Type = string(options.Type);
            obj.Nu = double(options.Nu);
            obj.Degree = double(options.Degree);
            obj.Coef0 = double(options.Coef0);
            obj.Probability = options.Probability;
            obj.Seed = double(options.Seed);
            obj.Solver = string(options.Solver);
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
            if obj.Kernel ~= "linear"
                if isnumeric(obj.KernelScale)
                    obj.FittedKernelScale = obj.KernelScale;
                else
                    obj.FittedKernelScale = patworks.internal.kernel.medianScale(standardized);
                end
            end

            pairs = nchoosek(1:count, 2);
            tasks = size(pairs, 1);
            if obj.Type == "nu"
                sizes = accumarray(codes, 1, [count, 1]);
                for index = 1:tasks
                    first = sizes(pairs(index, 1));
                    second = sizes(pairs(index, 2));
                    limit = 2 * min(first, second) / (first + second);
                    if obj.Nu > limit
                        error('patworks:classification:InfeasibleNu', ...
                            ['Nu=%g is infeasible for classes %d and %d: it must be at most ' ...
                            '2*min(n1,n2)/(n1+n2) = %.4g.'], obj.Nu, pairs(index, 1), ...
                            pairs(index, 2), limit);
                    end
                end
            end
            folds = cell(tasks, 1);
            if obj.Probability
                folds = probabilityFolds(codes, pairs, obj.Seed);
            end
            solver = obj.Solver;
            if solver == "auto"
                solver = "platt";
                if obj.Type == "nu"
                    solver = "wss2";
                end
            end
            workScale = 1 + 5 * obj.Probability;
            execution = patworks.internal.parallelPlan(tasks, NJobs=obj.NJobs, ...
                WorkEstimate=workScale * tasks * numel(X) * n, TaskName="native SVM class pairs");
            settings = struct('Kernel', obj.Kernel, 'KernelScale', obj.FittedKernelScale, ...
                'Degree', obj.Degree, 'Coef0', obj.Coef0, ...
                'Tolerance', obj.Tolerance, 'MaxIterations', obj.MaxIterations, ...
                'CacheSizeMB', obj.CacheSizeMB / (3 * execution.Concurrency), ...
                'Type', obj.Type, 'Nu', obj.Nu, 'Solver', solver, ...
                'Probability', obj.Probability);

            cost = obj.BoxConstraint * weights;
            if any(~isfinite(cost))
                error('patworks:classification:ClassWeights', ...
                    'Weighted box constraints must remain finite.');
            end

            outputs = patworks.internal.executeTasks( ...
                @(index) fitPair(standardized, codes, pairs(index, :), cost, settings, folds{index}), ...
                execution);
            results = cellfun(@(output) output.Model, outputs, UniformOutput=false);
            obj.ProbabilityA = [];
            obj.ProbabilityB = [];
            if obj.Probability
                sigmoids = cell2mat(cellfun(@(output) output.Sigmoid, outputs, UniformOutput=false));
                obj.ProbabilityA = sigmoids(:, 1).';
                obj.ProbabilityB = sigmoids(:, 2).';
            end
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

        function probabilities = predictProba(obj, X, options)
            %predictProba - Return Platt-calibrated class probabilities
            %   P = predictProba(FITTED, X) returns n-by-numel(Classes)
            %   probabilities (rows sum to one) for a model fitted with
            %   Probability=true; otherwise it raises
            %   patworks:classification:NoProbabilityModel.
            arguments
                obj
                X
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            X = patworks.internal.unwrapData(X);
            if obj.IsFitted && isempty(obj.ProbabilityA)
                error('patworks:classification:NoProbabilityModel', ...
                    'Fit SVMDA with Probability=true to use predictProba.');
            end
            data = obj.diagnostics(X);
            probabilities = data.Probabilities;
        end

        function data = diagnostics(obj, X, y, options)
            %DIAGNOSTICS - Return pairwise margins and class-voting evidence
            %   Labels Y and Metadata=M are accepted (as from a Pipeline)
            %   and ignored.
            arguments
                obj
                X
                y = [] %#ok<INUSA>
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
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
                            standardized(rows, :), model.SupportVectors, obj.Kernel, ...
                            obj.FittedKernelScale, obj.Degree, obj.Coef0);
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

            probabilities = [];
            if ~isempty(obj.ProbabilityA)
                pairwise = patworks.classification.internal.plattProbability( ...
                    margins, obj.ProbabilityA, obj.ProbabilityB);
                probabilities = patworks.classification.internal.pairwiseCoupling( ...
                    pairwise, obj.ClassPairs, numel(obj.Classes));
            end

            data = struct('Scores', scores, 'Votes', votes, 'PairwiseMargins', margins, ...
                'Classes', obj.Classes, 'ClassPairs', obj.ClassPairs, 'Converged', obj.Converged, ...
                'ScoreDefinition', "pair votes plus bounded margin tie-break; not probabilities", ...
                'Probabilities', probabilities);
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

function output = fitPair(X, codes, pair, cost, settings, folds)
    rows = codes == pair(1) | codes == pair(2);
    labels = ones(nnz(rows), 1);
    labels(codes(rows) == pair(2)) = -1;
    bounds = cost(codes(rows));
    Xpair = X(rows, :);
    model = binaryFit(Xpair, labels, bounds, settings);
    sigmoid = [NaN, NaN];
    if settings.Probability
        decision = crossValidatedDecision(Xpair, labels, bounds, settings, folds);
        [A, B] = patworks.classification.internal.plattSigmoidFit(decision, labels);
        sigmoid = [A, B];
    end
    output = struct('Model', model, 'Sigmoid', sigmoid);
end

function model = binaryFit(X, labels, bounds, settings)
    if settings.Solver == "platt"
        model = patworks.classification.internal.svmBinaryFit(X, labels, bounds, settings);
    else
        model = patworks.classification.internal.svcDualFit(X, labels, bounds, settings);
    end
end

function decision = crossValidatedDecision(X, labels, bounds, settings, folds)
    %crossValidatedDecision - Out-of-fold decision values for Platt scaling
    decision = zeros(size(labels));
    for fold = 1:max(folds)
        held = folds == fold;
        if ~any(held)
            continue
        end
        kept = ~held;
        positives = nnz(labels(kept) > 0);
        negatives = nnz(labels(kept) < 0);
        if positives == 0 || negatives == 0
            % One class in the training part: LIBSVM's convention.
            decision(held) = 1 - 2 * (positives == 0);
            continue
        end
        subSettings = settings;
        if settings.Type == "nu"
            subSettings.Nu = min(settings.Nu, 2 * min(positives, negatives) / (positives + negatives));
        end
        sub = binaryFit(X(kept, :), labels(kept), bounds(kept), subSettings);
        kernel = patworks.classification.internal.svmKernel(X(held, :), sub.SupportVectors, ...
            settings.Kernel, settings.KernelScale, settings.Degree, settings.Coef0);
        decision(held) = kernel * sub.Coefficients + sub.Bias;
    end
end

function folds = probabilityFolds(codes, pairs, seed)
    %probabilityFolds - Stratified internal CV folds for every class pair
    stream = RandStream('mrg32k3a', 'Seed', seed);
    folds = cell(size(pairs, 1), 1);
    for index = 1:size(pairs, 1)
        stream.Substream = index;
        pairCodes = codes(codes == pairs(index, 1) | codes == pairs(index, 2));
        count = min(5, numel(pairCodes));
        assignment = zeros(numel(pairCodes), 1);
        offset = 0;
        for side = 1:2
            members = find(pairCodes == pairs(index, side));
            members = members(randperm(stream, numel(members)));
            assignment(members) = mod(offset + (0:numel(members) - 1).', count) + 1;
            offset = offset + numel(members);
        end
        folds{index} = assignment;
    end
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
