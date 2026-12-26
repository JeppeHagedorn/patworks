classdef LocallyWeightedPLS < patworks.regression.internal.NativeRegressorBase
    %LocallyWeightedPLS - Fit a weighted PLS model around every new sample (LW-PLS)
    %   OBJ = patworks.regression.LocallyWeightedPLS(NumComponents=A) creates
    %   an unfitted locally weighted PLS model; FITTED = fit(OBJ,X,Y) (or
    %   fit(OBJ,D) for SpectralData D) stores the calibration set, and
    %   predict(FITTED,XNEW) fits, for every new sample, a PLS model in which
    %   calibration samples count more the closer they are to it, and
    %   predicts the sample from that local model. Use it when one global
    %   PLS model does not fit the whole range (curved response, several
    %   product grades, drifting process: just-in-time modelling); use PLS
    %   when a single linear model is good enough, and RandomForest or
    %   KernelPLS for smooth nonlinearity without local refits.
    %
    %   Options:
    %       NumComponents       - LVs of every local model (2)
    %       NumNeighbors        - use only the k nearest calibration samples
    %                             (Inf, default: all, weighted)
    %       Localization        - phi of the similarity weights
    %                             w = exp(-d/(std(d)*phi)) (1); smaller is
    %                             more local, Inf gives equal weights (one
    %                             unweighted PLS on the neighbours)
    %       DistanceSpace       - "scores" (default: global PLS scores) or
    %                             "x" (the centred, optionally scaled spectra)
    %       Distance            - "euclidean" (default) or "mahalanobis"
    %                             (Euclidean after whitening with the
    %                             calibration covariance of that space)
    %       NumGlobalComponents - LVs of the global PLS model that defines
    %                             the score space ([] = NumComponents)
    %       Scale               - false (default) centres only; true
    %                             autoscales the spectra but not the
    %                             responses (PLS autoscales both)
    %       NJobs               - parallel workers over blocks of new
    %                             samples ("auto")
    %
    %   Properties (after fit):
    %       GlobalModel        - fitted PLS defining the score space ([] for "x")
    %       TrainingX, TrainingY - stored (scaled) calibration spectra and responses
    %       XMean, XScale      - centring and scaling of the spectra
    %       Coordinates        - calibration rows in the distance space
    %       Whitening          - upper Cholesky factor R of the covariance
    %                            used by Distance="mahalanobis" ([] otherwise)
    %       AppliedRegularization - shrinkage that made that covariance
    %                            invertible (0 when none was needed)
    %       NumSamples, NumResponses
    %
    %   Methods:
    %       [Y,DETAILS] = predict(FITTED,X) - predictions; DETAILS has
    %           NeighborIndices (m-by-k), Weights (m-by-k, largest 1),
    %           EffectiveNumNeighbors ((sum w)^2/sum w^2),
    %           NumComponentsUsed per new sample and Execution (the
    %           parallel plan)
    %       diagnostics(FITTED,X,Y) - predictions, residuals and metrics
    %       score(FITTED,X,Y,SampleWeights=W) - R² averaged over responses
    %   Methods take SpectralData or a matrix; fit and predict take
    %   Metadata=M from a pipeline and ignore it.
    %
    %   Notes:
    %       Weights follow Kim et al. (2011, 2013): d is the distance of
    %       each calibration sample (or each of the NumNeighbors nearest) to
    %       the new one and w = exp(-(d-min(d))/(std(d)*phi)) (the shift by
    %       min(d) only rescales w and avoids underflow). The local model is
    %       weighted NIPALS PLS: weighted means, w = X'WY (leading singular
    %       vector for several responses), t = Xw, p = X'Wt/(t'Wt),
    %       c = Y'Wt/(t'Wt), X deflated; it stops early when the weighted
    %       data run out of rank.
    %       With Localization=Inf and all neighbours the prediction is
    %       equal to that of PLS (default Algorithm) for one response, or
    %       with Scale=false; PLS(Scale=true) also autoscales the responses,
    %       this model scales only the spectra. With several responses
    %       PLS(Algorithm="simpls") is a slightly different model.
    %       predict costs O(m*k*p*A) for m new samples (one weighted PLS per
    %       sample) plus O(m*n*d) for the distances; fit only stores data.
    %       Choose NumComponents, NumNeighbors and Localization by
    %       cross-validation (gridSearch).
    %       References: Naes, Isaksson & Kowalski (1990) Anal. Chem. 62,
    %       664 (locally weighted regression); Centner & Massart (1998)
    %       Anal. Chem. 70, 4206; Kim, Kano, Nakagawa & Hasebe (2011) Int. J.
    %       Pharm. 421, 269; Kim, Okajima, Kano & Hasebe (2013) Chemom.
    %       Intell. Lab. Syst. 124, 43.
    %       Guide: docs/MODELS.md (local and kernel models).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       template = patworks.regression.LocallyWeightedPLS(NumComponents=3, NumNeighbors=25);
    %       model = fit(template, d.role("calibration"));
    %       patworks.plot.predicted(model, d.role("calibration"), d.role("test"));
    %
    %   See also patworks.regression.PLS, patworks.regression.KernelPLS,
    %   patworks.regression.KNN, patworks.modelSelection.gridSearch

    properties (SetAccess = private)
        NumComponents = 2 % LVs of every local model
        NumNeighbors = Inf % Calibration samples used per prediction
        Localization = 1 % phi of the similarity weights
        DistanceSpace = "scores" % "scores" or "x"
        Distance = "euclidean" % "euclidean" or "mahalanobis"
        NumGlobalComponents = [] % LVs of the global score model ([] = NumComponents)
        Scale = false % Autoscale the spectra
        NJobs = "auto" % Parallel workers over blocks of new samples
        GlobalModel = [] % Fitted global PLS (DistanceSpace="scores")
        TrainingX = [] % Centred (and scaled) calibration spectra
        TrainingY = [] % Calibration responses
        XMean = [] % Calibration means
        XScale = [] % Calibration SDs or ones
        Coordinates = [] % Calibration rows in the (whitened) distance space
        Whitening = [] % Cholesky factor of the distance covariance
        AppliedRegularization = 0 % Shrinkage of the distance covariance
    end

    methods
        function obj = LocallyWeightedPLS(options)
            arguments
                options.NumComponents (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 2
                options.NumNeighbors (1,1) {mustBeNumeric,mustBeReal,mustBePositive} = Inf
                options.Localization (1,1) {mustBeNumeric,mustBeReal,mustBePositive} = 1
                options.DistanceSpace {mustBeTextScalar,mustBeMember(options.DistanceSpace,["scores","x"])} = "scores"
                options.Distance {mustBeTextScalar,mustBeMember(options.Distance,["euclidean","mahalanobis"])} = "euclidean"
                options.NumGlobalComponents {mustBeNumeric,mustBeReal} = []
                options.Scale (1,1) {mustBeA(options.Scale,'logical')} = false
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
            end
            neighbors = double(options.NumNeighbors);
            if ~(isinf(neighbors) || neighbors == fix(neighbors))
                error('patworks:regression:NumNeighbors', ...
                    'NumNeighbors must be a positive integer or Inf.');
            end
            globalCount = double(options.NumGlobalComponents);
            if ~isempty(globalCount) && ~(isscalar(globalCount) && isfinite(globalCount) && ...
                    globalCount >= 1 && globalCount == fix(globalCount))
                error('patworks:regression:NumGlobalComponents', ...
                    'NumGlobalComponents must be empty or a positive integer.');
            end
            obj.NumComponents = double(options.NumComponents);
            obj.NumNeighbors = neighbors;
            obj.Localization = double(options.Localization);
            obj.DistanceSpace = string(options.DistanceSpace);
            obj.Distance = string(options.Distance);
            obj.NumGlobalComponents = globalCount;
            obj.Scale = options.Scale;
            obj.NJobs = options.NJobs;
        end

        function obj = fit(obj, X, Y, options)
            %FIT - Store the calibration set and the distance space
            arguments
                obj
                X {patworks.internal.mustBeDataInput}
                Y = []
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            [obj, X, Y] = obj.beginFit(X, Y);
            [n, p] = size(X);
            if obj.NumComponents > min(n - 1, p)
                error('patworks:regression:TooManyComponents', ...
                    'NumComponents must not exceed min(samples-1, variables) = %d.', min(n - 1, p));
            end
            if obj.NumNeighbors < obj.NumComponents + 1
                error('patworks:regression:NumNeighbors', ...
                    'NumNeighbors must exceed NumComponents.');
            end
            obj.XMean = mean(X, 1);
            obj.XScale = ones(1, p);
            if obj.Scale
                obj.XScale = patworks.internal.columnSD(X);
            end
            obj.TrainingX = (X - obj.XMean) ./ obj.XScale;
            obj.TrainingY = Y;
            obj.GlobalModel = [];
            if obj.DistanceSpace == "scores"
                count = obj.NumGlobalComponents;
                if isempty(count)
                    count = obj.NumComponents;
                end
                if count > min(n - 1, p)
                    error('patworks:regression:TooManyComponents', ...
                        'NumGlobalComponents must not exceed min(samples-1, variables) = %d.', min(n - 1, p));
                end
                obj.GlobalModel = fit(patworks.regression.PLS(NumComponents=count, Scale=obj.Scale), X, Y);
                coordinates = obj.GlobalModel.transform(X);
            else
                coordinates = obj.TrainingX;
            end
            obj.Whitening = [];
            obj.AppliedRegularization = 0;
            if obj.Distance == "mahalanobis"
                [obj.Whitening, obj.AppliedRegularization] = ...
                    patworks.internal.shrinkCovariance(cov(coordinates), 0);
                coordinates = coordinates / obj.Whitening;
            end
            obj.Coordinates = coordinates;
            obj.IsFitted = true;
        end

        function [Y, details] = predict(obj, X, options)
            %PREDICT - Fit a weighted PLS model around each new sample
            arguments
                obj
                X {patworks.internal.mustBeDataInput}
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            X = obj.predictorMatrix(X);
            m = size(X, 1);
            Z = (X - obj.XMean) ./ obj.XScale;
            if obj.DistanceSpace == "scores"
                coordinates = obj.GlobalModel.transform(X);
            else
                coordinates = Z;
            end
            if ~isempty(obj.Whitening)
                coordinates = coordinates / obj.Whitening;
            end
            k = min(obj.NumNeighbors, obj.NumSamples);
            [neighbors, distances] = patworks.internal.neighborSearch( ...
                coordinates, obj.Coordinates, k, "euclidean");

            blockSize = max(1, ceil(m / 32));
            starts = 1:blockSize:m;
            execution = patworks.internal.parallelPlan(numel(starts), NJobs=obj.NJobs, ...
                WorkEstimate=m * k * obj.NumFeaturesIn * obj.NumComponents, ...
                TaskName="locally weighted PLS predictions");
            trainingX = obj.TrainingX;
            trainingY = obj.TrainingY;
            components = obj.NumComponents;
            phi = obj.Localization;
            parts = patworks.internal.executeTasks(@(b) predictBlock( ...
                starts(b):min(m, starts(b) + blockSize - 1), Z, neighbors, distances, ...
                trainingX, trainingY, components, phi), execution);
            parts = vertcat(parts{:});
            Y = vertcat(parts.Y);
            if nargout > 1
                details = struct('NeighborIndices', neighbors, ...
                    'Weights', vertcat(parts.Weights), ...
                    'EffectiveNumNeighbors', vertcat(parts.Effective), ...
                    'NumComponentsUsed', vertcat(parts.Components), ...
                    'Execution', execution);
            end
        end
    end
end

function part = predictBlock(rows, Z, neighbors, distances, trainingX, trainingY, components, phi)
    count = numel(rows);
    q = size(trainingY, 2);
    Y = zeros(count, q);
    weights = zeros(count, size(neighbors, 2));
    effective = zeros(count, 1);
    used = zeros(count, 1);
    for r = 1:count
        row = rows(r);
        d = distances(row, :).';
        spread = std(d);
        if isinf(phi) || ~(spread > 0)
            w = ones(size(d));
        else
            w = exp(-(d - min(d)) / (spread * phi));
        end
        index = neighbors(row, :);
        [Y(r, :), used(r)] = weightedPLS(Z(row, :), trainingX(index, :), trainingY(index, :), w, components);
        weights(r, :) = w.';
        effective(r) = sum(w)^2 / sum(w.^2);
    end
    part = struct('Y', Y, 'Weights', weights, 'Effective', effective, 'Components', used);
end

function [prediction, used] = weightedPLS(query, X, Y, w, components)
    % Weighted NIPALS PLS of Y on X with row weights w, applied to one query.
    total = sum(w);
    xMean = (w.' * X) / total;
    yMean = (w.' * Y) / total;
    X = X - xMean;
    Yc = Y - yMean;
    query = query - xMean;
    prediction = yMean;
    used = 0;
    firstNorm = [];
    for a = 1:components
        covariance = X.' * (w .* Yc);
        if size(covariance, 2) == 1
            direction = covariance;
        else
            [left, ~, ~] = svd(covariance, 'econ');
            direction = left(:, 1) * norm(covariance);
        end
        magnitude = norm(direction);
        if isempty(firstNorm)
            firstNorm = magnitude;
        end
        if ~(magnitude > 1e-12 * firstNorm) || ~(magnitude > 0)
            break
        end
        direction = direction / magnitude;
        t = X * direction;
        weighted = w .* t;
        tt = t.' * weighted;
        if ~(tt > 0)
            break
        end
        loading = (X.' * weighted) / tt;
        c = (Yc.' * weighted) / tt;
        score = query * direction;
        prediction = prediction + score * c.';
        query = query - score * loading.';
        X = X - t * loading.';
        used = a;
    end
end
