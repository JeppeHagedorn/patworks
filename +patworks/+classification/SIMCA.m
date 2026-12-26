classdef SIMCA
    %SIMCA - Accept or reject membership of each class with one PCA per class
    %   OBJ = patworks.classification.SIMCA(NumComponents=A) creates an
    %   unfitted classifier; FITTED = fit(OBJ,X,LABELS) (or fit(OBJ,D) for
    %   SpectralData D with a class column) fits a separate PCA
    %   to each class with limits on its Q residual and Hotelling T²
    %   (soft independent modelling of class analogy, Wold and Sjostrom
    %   1977). predict(FITTED,XNEW) accepts a sample into every class whose
    %   limits it meets, so a sample can fit one class, several or none. Use
    %   it for authentication and when unknown classes may appear; use PLSDA
    %   or SVMDA when every sample belongs to one of the known classes.
    %
    %   Options:
    %       NumComponents  - PCA components per class (2), a scalar or one
    %                        count per class (in sorted class order)
    %       Scale          - autoscale within each class (false: centre only)
    %       Confidence     - level of the Q and T² limits (0.95)
    %       Rule           - acceptance: "both" (default; Q and T² within
    %                        limits), "q", "t2", or "combined"
    %                        (sqrt((Q/Qlim)² + (T²/T²lim)²) <= sqrt(2))
    %       PredictionRule - "strict" (default): a string label, "" when no
    %                        class or several accept; "mostprobable": always
    %                        the nearest class, in the original label type
    %       NJobs          - parallel workers over classes ("auto")
    %
    %   Properties (after fit):
    %       Classes          - sorted class labels
    %       ClassModels      - one struct per class: Mean, Scale, Loadings,
    %                          Eigenvalues, QLimit, T2Limit, XScores, TrainingQ
    %       NumComponentsFitted - components kept per class
    %
    %   Methods:
    %       [LABELS,D] = predict(FITTED,X) - labels; D as from diagnostics
    %       diagnostics(FITTED,X) - Membership (n-by-classes logical),
    %                     IsRejected, IsAmbiguous, QResiduals, HotellingT2,
    %                     ReducedQ and ReducedT2 (value/limit), NearestClass
    %       score(FITTED,X,LABELS,SampleWeights=W) - accuracy; a rejected
    %                     sample counts as wrong
    %   Methods take SpectralData or a matrix; fit accepts Metadata=M and
    %   ignores it. With SpectralData D and no LABELS, fit and score take the
    %   labels from D.classLabels() (Samples.Class or ClassColumn), never from
    %   D.Y (patworks:data:NoClassLabels when there is none).
    %
    %   Notes:
    %       With the strict rule a sample can be assigned to no class: it
    %       gets "" (read IsRejected and IsAmbiguous to tell why).
    %       Confidence applies to each limit. With Rule="both" a member must
    %       pass two checks, so at 95 % about 10 % of new true members are
    %       rejected (more for small classes: about 15 % in a simulation with
    %       20 samples); with "q" or "t2" alone about 5 %.
    %       Each class needs at least three samples; components are capped
    %       at the class rank, n-2 and p-1.
    %       Guide: docs/MODELS.md (classification).
    %
    %   Example:
    %       d = patworks.datasets.load("iris");
    %       model = fit(patworks.classification.SIMCA(NumComponents=2), d);  % labels: d.Samples.Class
    %       labels = predict(model, d);
    %       fprintf("%d of %d samples not assigned\n", nnz(labels == ""), numel(labels));
    %       patworks.plot.classScores(model, d, Classes=["versicolor" "virginica"]);
    %
    %   See also patworks.classification.PLSDA, patworks.classification.SVMDA,
    %   patworks.decomposition.PCA, patworks.plot.classScores

    properties (SetAccess = private)
        NumComponents = 2
        Scale = false
        Confidence = 0.95
        Rule = "both"
        PredictionRule = "strict"
        NJobs = "auto"
        IsFitted = false
        NumFeaturesIn = 0
        NumFeaturesOut = 0
        NumSamples = 0
        Classes = []
        ClassModels = {}
        NumComponentsFitted = []
        Execution = struct()
    end

    methods
        function obj = SIMCA(options)
            arguments
                options.NumComponents {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 2
                options.Scale (1,1) {mustBeA(options.Scale,'logical')} = false
                options.Confidence (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeGreaterThan(options.Confidence,0),mustBeLessThan(options.Confidence,1)} = 0.95
                options.Rule {mustBeTextScalar,mustBeMember(options.Rule,["both","q","t2","combined"])} = "both"
                options.PredictionRule {mustBeTextScalar,mustBeMember(options.PredictionRule,["strict","mostprobable"])} = "strict"
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
            end
            if isempty(options.NumComponents) || ~isvector(options.NumComponents)
                error('patworks:classification:Components', ...
                    'Supply one count or a count per class.');
            end
            obj.NumComponents = reshape(double(options.NumComponents), 1, []);
            obj.Scale = options.Scale;
            obj.Confidence = double(options.Confidence);
            obj.Rule = string(options.Rule);
            obj.PredictionRule = string(options.PredictionRule);
            obj.NJobs = options.NJobs;
        end

        function obj = fit(obj, X, y, options)
            %FIT - Fit class-specific PCA and predictive distance limits
            arguments
                obj
                X {patworks.internal.mustBeDataInput}
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            y = patworks.internal.dataResponses(obj, X, y);
            [X, y] = patworks.internal.unwrapData(X, y);
            mustBeFinite(X);
            X = patworks.internal.matrix(X);
            [classes, codes] = patworks.classification.internal.nativeClassLabels(y, size(X, 1));
            counts = obj.NumComponents;
            classCount = numel(classes);
            if ~ismember(numel(counts), [1, classCount])
                error('patworks:classification:Components', ...
                    'Supply one component count per observed class.');
            end
            if isscalar(counts)
                counts = repmat(counts, 1, classCount);
            end
            samples = accumarray(codes, 1, [classCount, 1]);
            if any(samples < 3)
                error('patworks:classification:ClassSamples', ...
                    'Every modeled class requires at least three training rows.');
            end

            obj.IsFitted = false;
            execution = patworks.internal.parallelPlan(classCount, NJobs=obj.NJobs, ...
                WorkEstimate=numel(X) * min(size(X)) * classCount, ...
                TaskName="native SIMCA class models");
            settings = struct('Scale', obj.Scale, 'Confidence', obj.Confidence);
            obj.ClassModels = patworks.internal.executeTasks( ...
                @(index) fitClass(X(codes == index, :), counts(index), settings), execution);

            obj.NumComponentsFitted = reshape( ...
                cellfun(@(model) model.NumComponents, obj.ClassModels), 1, []);
            obj.Classes = classes;
            obj.NumFeaturesIn = size(X, 2);
            obj.NumFeaturesOut = classCount;
            obj.NumSamples = size(X, 1);
            obj.Execution = execution;
            obj.IsFitted = true;
        end

        function [labels, data] = predict(obj, X, options)
            %PREDICT - Return strict strings or nearest original class labels
            arguments
                obj
                X
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            X = patworks.internal.unwrapData(X);
            data = obj.diagnostics(X);
            labels = data.NearestClass;
            if obj.PredictionRule == "strict"
                labels = repmat("", size(data.Membership, 1), 1);
                accepted = sum(data.Membership, 2) == 1;
                [~, index] = max(data.Membership, [], 2);
                labels(accepted) = string(obj.Classes(index(accepted)));
            end
        end

        function data = diagnostics(obj, X, y, options)
            %DIAGNOSTICS - Return Q, T2 and open-set class membership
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
                error('patworks:estimator:NotFitted', 'Fit SIMCA before prediction.');
            end
            X = patworks.internal.matrix(X);
            if size(X, 2) ~= obj.NumFeaturesIn
                error('patworks:estimator:FeatureMismatch', 'Predictor width differs from fitted SIMCA.');
            end

            count = numel(obj.ClassModels);
            n = size(X, 1);
            q = zeros(n, count);
            t2 = zeros(n, count);
            qLimits = zeros(1, count);
            t2Limits = zeros(1, count);

            for index = 1:count
                model = obj.ClassModels{index};
                Z = (X - model.Mean) ./ model.Scale;
                scores = Z * model.Loadings;
                residual = Z - scores * model.Loadings.';
                q(:, index) = sum(residual.^2, 2);
                eigSlice = reshape(model.Eigenvalues(1:model.NumComponents), 1, []);
                t2(:, index) = sum(scores.^2 ./ eigSlice, 2);
                qLimits(index) = model.QLimit;
                t2Limits(index) = model.T2Limit;
            end

            rq = q ./ qLimits;
            rt = t2 ./ t2Limits;
            switch obj.Rule
                case "both"
                    membership = rq <= 1 & rt <= 1;
                case "q"
                    membership = rq <= 1;
                case "t2"
                    membership = rt <= 1;
                case "combined"
                    membership = hypot(rq, rt) <= sqrt(2);
            end
            membership = membership & isfinite(rq) & isfinite(rt);
            [~, nearest] = min(hypot(rq, rt), [], 2);

            data = struct('Membership', membership, 'IsRejected', ~any(membership, 2), ...
                'IsAmbiguous', sum(membership, 2) > 1, 'QResiduals', q, 'HotellingT2', t2, ...
                'ReducedQ', rq, 'ReducedT2', rt, 'QLimits', qLimits, 'T2Limits', t2Limits, ...
                'Classes', {obj.Classes}, 'NearestClass', {obj.Classes(nearest)}, ...
                'DecisionRule', obj.Rule, 'Confidence', obj.Confidence);
        end

        function value = score(obj, X, y, options)
            %SCORE - Return accuracy with strict rejection counted incorrect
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
            value = patworks.metrics.accuracy(string(y(:)), string(obj.predict(X)), ...
                SampleWeights=options.SampleWeights);
        end
    end
end

function model = fitClass(X, requested, settings)
    [n, p] = size(X);
    center = mean(X, 1);
    % The mean of repeated decimals is off by rounding: centre a constant
    % band exactly, so that a class of identical rows has rank zero.
    [sd, constant] = patworks.internal.columnSD(X);
    center(constant) = X(1, constant);
    scale = ones(1, p);
    if settings.Scale
        scale = sd;
    end
    Z = (X - center) ./ scale;

    [~, singular, loadings] = svd(Z, 'econ');
    values = diag(singular).^2 / (n - 1);
    if any(~isfinite(values))
        error('patworks:classification:NumericalRange', ...
            'Class covariance exceeded numeric range; rescale predictors.');
    end
    rankValue = 0;
    if ~isempty(values)
        rankValue = nnz(values > max(n, p) * eps(max(values)));
    end

    count = min([requested, rankValue, n - 2, p - 1]);
    retained = loadings(:, 1:count);
    scores = Z * retained;
    residual = Z - scores * retained.';

    energy = max([sum(values), max(abs(Z), [], 'all')^2, realmin]);
    floorQ = max(realmin, 64 * p * eps(energy));
    [qLimit, qMethod] = residualLimit(values(count+1:end), settings.Confidence, floorQ);

    t2Limit = 1;
    if count > 0
        z = betaincinv(settings.Confidence, count / 2, (n - count) / 2);
        quantile = ((n - count) / count) * z / (1 - z);
        t2Limit = count * (n^2 - 1) / (n * (n - count)) * quantile;
    end

    model = struct('Mean', center, 'Scale', scale, 'Loadings', retained, ...
        'Eigenvalues', values, 'NumComponents', count, 'RequestedComponents', requested, ...
        'NumericalRank', rankValue, 'NumSamples', n, 'QLimit', qLimit, ...
        'T2Limit', t2Limit, 'QLimitMethod', qMethod, 'XScores', scores, ...
        'TrainingQ', sum(residual.^2, 2));
end

function [limit, method] = residualLimit(values, confidence, floorValue)
    values = max(values, 0);
    method = "Jackson-Mudholkar";
    maximum = max([values; 0]);
    if maximum <= 0
        limit = floorValue;
        method = "numerical-residual-floor";
        return
    end

    scaled = values / maximum;
    theta1 = sum(scaled);
    theta2 = sum(scaled.^2);
    theta3 = sum(scaled.^3);
    if maximum * theta1 <= floorValue
        limit = floorValue;
        method = "numerical-residual-floor";
        return
    end

    h = 1 - 2 * theta1 * theta3 / (3 * theta2^2);
    normal = sqrt(2) * erfinv(2 * confidence - 1);
    term = 1 + normal * sqrt(2 * theta2) * h / theta1 + theta2 * h * (h - 1) / theta1^2;
    if h > 0 && term > 0
        unitLimit = theta1 * term^(1 / h);
    else
        degrees = theta1^2 / theta2;
        unitLimit = (theta2 / theta1) * 2 * gammaincinv(confidence, degrees / 2);
        method = "scaled-chi-square-moment-fallback";
    end

    limit = max(maximum * unitLimit, floorValue);
    if ~isfinite(limit)
        error('patworks:classification:NumericalRange', ...
            'Residual limit exceeded numeric range; rescale predictors.');
    end
end
