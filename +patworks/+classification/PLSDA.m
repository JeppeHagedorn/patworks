classdef PLSDA < patworks.regression.PLS
    %PLSDA - Assign each sample to the nearest class in PLS score space (PLS-DA)
    %   OBJ = patworks.classification.PLSDA(NumComponents=A) creates an
    %   unfitted classifier; FITTED = fit(OBJ,X,LABELS) (or fit(OBJ,D) for
    %   SpectralData D with a class column) codes the classes as
    %   0/1 indicator responses, fits PLS to them and stores each class's
    %   mean score (centroid); predict(FITTED,XNEW) returns the class whose
    %   centroid is nearest. Use it to discriminate between known classes,
    %   every sample getting exactly one; use SIMCA when a sample may belong
    %   to no class (or several) and new classes may appear, and SVMDA for
    %   nonlinear boundaries.
    %
    %   Options:
    %       NumComponents - number of LVs (2); choose by cross-validation
    %                       (patworks.modelSelection.plsdaPathSearch)
    %       Scale         - false (default) centres only; true autoscales
    %                       every variable, as in PLS
    %       Algorithm     - 1 (default) or 2, as in PLS
    %       DType         - "double" (default) or "single"
    %       MissingX      - calibration spectra with missing values (NaN):
    %                       "error" (default) or "em" (iterative imputation
    %                       with the PLS X model, as in PLS)
    %       MaxIterations - imputation iterations of MissingX="em" (500)
    %       Tolerance     - relative change of the imputed values that
    %                       stops MissingX="em" (1e-8)
    %
    %   Properties (after fit):
    %       Classes   - sorted class labels, in the type of LABELS
    %       Centroids - classes-by-A mean scores per class
    %       XScores, XLoadings, ExplainedXVarianceRatio, ... - as in PLS
    %
    %   Methods:
    %       predict(FITTED,X)          - class labels
    %       predictProba(FITTED,X)     - softmax of minus the centroid
    %                                    distances (not calibrated probabilities)
    %       decisionFunction(FITTED,X) - minus the distances (two classes:
    %                                    distance to class 1 minus class 2)
    %       predictClassPath(FITTED,X) - labels for 1..A LVs, one column each
    %       score(FITTED,X,LABELS,SampleWeights=W) - accuracy
    %       transform, diagnostics     - scores and Q residuals, as in PLS
    %   Methods take SpectralData or a matrix; Metadata=M is passed through.
    %   transform, predict, predictProba, decisionFunction and diagnostics
    %   take MissingX="error" (default), "tsr" or "pmp" for new samples with
    %   missing variables (NaN), as in PLS; "tsr" needs the calibration
    %   covariance, which PLSDA stores only when fitted with MissingX="em"
    %   (otherwise use "pmp"). A model fitted with MissingX="em" (gaps in the
    %   calibration spectra imputed as in PLS; class centroids from the
    %   scores of the completed data) defaults to "tsr" for input with NaN.
    %
    %   Decision rule: the labels are coded as an n-by-C 0/1 indicator
    %   matrix (one column per class) and fitted by PLS2 with Improved
    %   Kernel PLS (Barker & Rayens 2003). Each class's centroid is the mean
    %   of its calibration X-scores. A sample is assigned to the class whose
    %   centroid is nearest in plain Euclidean distance over the A score
    %   columns, d_c = ||t - centroid_c||. The predicted indicators Y-hat
    %   are not used: this is neither the largest-Y-hat rule nor a 0.5 (or
    %   Bayes) threshold on Y-hat, rules many implementations use (see
    %   Brereton & Lloyd 2014), so results can differ from those.
    %   Implications:
    %       - The scores are not whitened (no Mahalanobis distance, no
    %         pooled within-class covariance as in LDA). Improved Kernel PLS
    %         scores are unnormalised, so each LV counts with its score
    %         spread: early LVs, which usually have the largest spread,
    %         dominate the distance and late LVs contribute little.
    %       - The distances are in the units of the scores, i.e. of X
    %         (after Scale). Multiplying X by a constant changes no
    %         assignment, but it sharpens or flattens predictProba, whose
    %         softmax of minus the distances is not a calibrated
    %         probability.
    %       - Class sizes (priors) are ignored. With two classes the
    %         boundary is the hyperplane in score space halfway between,
    %         and perpendicular to, the line joining the two centroids.
    %       - Ties go to the first class in sorted order.
    %
    %   Notes:
    %       With SpectralData D and no LABELS, fit and score take the labels
    %       from D's class column (D.classLabels(): Samples.Class, or the
    %       column named by ClassColumn), never from the numeric responses D.Y;
    %       without one they raise patworks:data:NoClassLabels.
    %       Scale defaults to false (mean centring only), as for PLS; pass
    %       Scale=true for variables in different units.
    %       With more LVs than the data support, the PLS fit warns
    %       patworks:regression:UnstableComponents (see
    %       patworks.regression.PLS); the extra score columns are zero and
    %       do not change the distances.
    %       Guide: docs/MODELS.md (classification).
    %
    %   Example:
    %       d = patworks.datasets.load("iris");
    %       model = fit(patworks.classification.PLSDA(NumComponents=3), d);  % labels: d.Samples.Class
    %       fprintf("Accuracy %.3f\n", score(model, d));
    %       patworks.plot.confusion(model, d);
    %
    %   References:
    %       Ståhle, L., Wold, S. (1987). Partial least squares analysis with
    %       cross-validation for the two-class problem: a Monte Carlo
    %       study. Journal of Chemometrics 1, 185-196.
    %       Barker, M., Rayens, W. (2003). Partial least squares for
    %       discrimination. Journal of Chemometrics 17, 166-173.
    %       Brereton, R.G., Lloyd, G.R. (2014). Partial least squares
    %       discriminant analysis: taking the magic away. Journal of
    %       Chemometrics 28, 213-225.
    %
    %   See also patworks.classification.SIMCA, patworks.classification.SVMDA,
    %   patworks.regression.PLS, patworks.modelSelection.plsdaPathSearch,
    %   patworks.plot.confusion

    properties (SetAccess = private)
        Classes = []   % Sorted distinct class labels in their original type
        Centroids = [] % Class score means, classes by components
    end

    methods
        function obj = PLSDA(options)
            arguments
                options.NumComponents (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 2
                options.Scale (1,1) {mustBeA(options.Scale,'logical')} = false
                options.Algorithm (1,1) {mustBeNumeric,mustBeReal,mustBeMember(options.Algorithm,[1 2])} = 1
                options.DType {mustBeTextScalar,mustBeMember(options.DType,["double","single"])} = "double"
                options.MissingX {mustBeTextScalar,mustBeMember(options.MissingX,["error","em"])} = "error"
                options.MaxIterations (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 500
                options.Tolerance (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = 1e-8
            end
            obj@patworks.regression.PLS( ...
                NumComponents=options.NumComponents, Scale=options.Scale, ...
                Algorithm=options.Algorithm, DType=options.DType, ...
                MissingX=options.MissingX, MaxIterations=options.MaxIterations, ...
                Tolerance=options.Tolerance);
        end

        function T = transform(obj, X, y, options)
            %TRANSFORM - Return predictor scores and ignore optional labels
            arguments
                obj (1,1) {mustBeA(obj,'patworks.classification.PLSDA')}
                X {patworks.internal.mustBeDataInput}
                y = [] %#ok<INUSA>
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
                options.MissingX {mustBeTextScalar, ...
                    mustBeMember(options.MissingX,["error","tsr","pmp"])}
            end
            [X, ~, metadata] = patworks.internal.unwrapData(X, [], options.Metadata);
            method = obj.missingMethod(options, X);
            if method == "error"
                mustBeFinite(X);
            end
            T = transform@patworks.regression.PLS(obj, X, Metadata=metadata, ...
                MissingX=method);
        end

        function [T, obj] = fitTransform(obj, X, y, options)
            %fitTransform - Fit class labels and return predictor scores
            arguments
                obj (1,1) {mustBeA(obj,'patworks.classification.PLSDA')}
                X {patworks.internal.mustBeDataInput}
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
            end
            y = patworks.internal.dataResponses(obj, X, y);
            [X, y, metadata] = patworks.internal.unwrapData(X, y, options.Metadata);
            if obj.MissingX ~= "em"
                mustBeFinite(X);
            end
            obj = obj.fit(X, y, Metadata=metadata);
            T = obj.transform(X, Metadata=metadata);
        end

        function labels = predict(obj, X, options)
            %PREDICT - Assign the nearest class centroid in score space
            arguments
                obj (1,1) {mustBeA(obj,'patworks.classification.PLSDA')}
                X {patworks.internal.mustBeDataInput}
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
                options.MissingX {mustBeTextScalar, ...
                    mustBeMember(options.MissingX,["error","tsr","pmp"])}
            end
            X = patworks.internal.unwrapData(X);
            method = obj.missingMethod(options, X);
            if method == "error"
                mustBeFinite(X);
            end
            scores = obj.transform(X, MissingX=method);
            [~, indices] = min(scoreDistances(scores, obj.Centroids), [], 2);
            labels = obj.Classes(indices);
        end

        function probabilities = predictProba(obj, X, options)
            %predictProba - Return softmax pseudo-probabilities from distances
            arguments
                obj (1,1) {mustBeA(obj,'patworks.classification.PLSDA')}
                X {patworks.internal.mustBeDataInput}
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
                options.MissingX {mustBeTextScalar, ...
                    mustBeMember(options.MissingX,["error","tsr","pmp"])}
            end
            X = patworks.internal.unwrapData(X);
            method = obj.missingMethod(options, X);
            if method == "error"
                mustBeFinite(X);
            end
            scores = obj.transform(X, MissingX=method);
            probabilities = distancesToProba(scoreDistances(scores, obj.Centroids));
        end

        function [labels, probabilities, decisions] = predictClassPath(obj, X, options)
            %predictClassPath - Classify at every leading component count
            arguments
                obj (1,1) {mustBeA(obj,'patworks.classification.PLSDA')}
                X {patworks.internal.mustBeDataInput}
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
            end
            [X, ~, metadata] = patworks.internal.unwrapData(X, [], options.Metadata);
            mustBeFinite(X);
            scores = obj.transform(X, Metadata=metadata);
            n = size(scores, 1);
            counts = obj.NumComponents;
            classes = numel(obj.Classes);
            decisionColumns = classes - (classes == 2);

            indices = zeros(n, counts);
            probabilities = zeros(n, classes * (nargout > 1), counts, 'like', scores);
            decisions = zeros(n, decisionColumns * (nargout > 2), counts, 'like', scores);
            for count = 1:counts
                distances = scoreDistances(scores(:, 1:count), obj.Centroids(:, 1:count));
                [~, indices(:, count)] = min(distances, [], 2);
                if nargout > 1
                    probabilities(:, :, count) = distancesToProba(distances);
                end
                if nargout > 2
                    decisions(:, :, count) = distancesToDecision(distances, classes);
                end
            end
            labels = reshape(obj.Classes(indices(:)), n, counts);
        end

        function scores = decisionFunction(obj, X, options)
            %decisionFunction - Return confidence scores from class distances
            arguments
                obj (1,1) {mustBeA(obj,'patworks.classification.PLSDA')}
                X {patworks.internal.mustBeDataInput}
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
                options.MissingX {mustBeTextScalar, ...
                    mustBeMember(options.MissingX,["error","tsr","pmp"])}
            end
            X = patworks.internal.unwrapData(X);
            method = obj.missingMethod(options, X);
            if method == "error"
                mustBeFinite(X);
            end
            distances = scoreDistances(obj.transform(X, MissingX=method), obj.Centroids);
            scores = distancesToDecision(distances, numel(obj.Classes));
        end

        function accuracy = score(obj, X, y, options)
            %SCORE - Calculate classification accuracy
            arguments
                obj (1,1) {mustBeA(obj,'patworks.classification.PLSDA')}
                X {patworks.internal.mustBeDataInput}
                y = []
                options.SampleWeights = []
            end
            y = patworks.internal.dataResponses(obj, X, y);
            [X, y] = patworks.internal.unwrapData(X, y);
            if obj.MissingX ~= "em"
                mustBeFinite(X);
            end
            if isempty(y)
                error('patworks:estimator:MissingResponses', 'Supply responses Y (or a SpectralData with responses).');
            end
            predicted = obj.predict(X);
            y = validateLabels(y, numel(predicted));
            weights = patworks.regression.internal.sampleWeights(options.SampleWeights, numel(predicted));
            if isnumeric(predicted) || islogical(predicted)
                correct = predicted == y;
            else
                correct = string(predicted) == string(y);
            end
            accuracy = sum(weights .* correct) / sum(weights);
        end

        function data = diagnostics(obj, X, y, options)
            %DIAGNOSTICS - Return latent scores, predictions and Q residuals
            %   Class labels stored in a patworks.SpectralData are not used
            %   as regression targets; pass Y explicitly.
            arguments
                obj (1,1) {mustBeA(obj,'patworks.classification.PLSDA')}
                X {patworks.internal.mustBeDataInput}
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
                options.MissingX {mustBeTextScalar, ...
                    mustBeMember(options.MissingX,["error","tsr","pmp"])}
            end
            X = patworks.internal.unwrapData(X);
            data = diagnostics@patworks.regression.PLS(obj, X, y, Metadata=options.Metadata, ...
                MissingX=obj.missingMethod(options, X));
        end

        function names = getFeatureNamesOut(obj, inputFeatures)
            %getFeatureNamesOut - Return names of the latent class components
            arguments
                obj
                inputFeatures = []
            end
            getFeatureNamesOut@patworks.regression.PLS(obj, inputFeatures);
            names = "plsda" + string(0:obj.NumComponents-1);
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, y, metadata)
            n = size(X, 1);
            y = validateLabels(y, n);
            if iscategorical(y)
                [names, ~, group] = unique(string(y));
                classes = categorical(names, categories(y), 'Ordinal', isordinal(y));
            else
                [classes, ~, group] = unique(y);
            end
            count = numel(classes);
            indicator = zeros(n, count);
            if count > 1
                indicator(sub2ind([n, count], (1:n).', group)) = 1;
            end
            obj = fitWithContextCore@patworks.regression.PLS(obj, X, indicator, metadata);
            obj.Classes = classes(:);
            obj.Centroids = zeros(count, obj.NumComponents, 'like', obj.XScores);
            for classIndex = 1:count
                obj.Centroids(classIndex, :) = mean(obj.XScores(group == classIndex, :), 1);
            end
        end
    end
end

function distances = scoreDistances(scores, centroids)
    % Euclidean distance from every row of SCORES to every centroid, in the
    % unwhitened score space (see "Decision rule" in the class help), from
    % ||t||^2 + ||c||^2 - 2*t*c' in one matrix product. Cancellation can make
    % the squared distance slightly negative; it is clamped at 0.
    squared = sum(scores.^2, 2) + sum(centroids.^2, 2).' - 2 * (scores * centroids.');
    distances = sqrt(max(squared, 0));
end

function probabilities = distancesToProba(distances)
    negDist = -distances;
    values = exp(negDist - max(negDist, [], 2));
    probabilities = values ./ sum(values, 2);
end

function scores = distancesToDecision(distances, numClasses)
    if numClasses == 2
        scores = distances(:, 1) - distances(:, 2);
    else
        scores = -distances;
    end
end

function labels = validateLabels(labels, count)
    accepted = isnumeric(labels) || islogical(labels) || ...
        isstring(labels) || iscellstr(labels) || iscategorical(labels);
    if ~accepted || ~isvector(labels) || numel(labels) ~= count || isempty(labels)
        error('patworks:classification:InvalidLabels', 'Supply one discrete class label per sample.');
    end
    if isnumeric(labels)
        if ~isreal(labels) || any(~isfinite(labels)) || any(fix(labels) ~= labels)
            error('patworks:classification:InvalidLabels', 'Numeric class labels must be finite integers.');
        end
    elseif (isstring(labels) && any(ismissing(labels))) || ...
            (iscategorical(labels) && any(isundefined(labels)))
        error('patworks:classification:InvalidLabels', 'Class labels cannot be missing.');
    end
    labels = labels(:);
end
