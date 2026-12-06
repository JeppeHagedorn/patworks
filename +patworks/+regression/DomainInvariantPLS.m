classdef DomainInvariantPLS
    %DomainInvariantPLS - PLS that also fits a new instrument or condition without its references
    %   OBJ = patworks.regression.DomainInvariantPLS(NumComponents=A) creates
    %   an unfitted model. FITTED = fit(OBJ,XSOURCE,Y,XTARGET) fits PLS on the
    %   labelled source spectra while penalising directions whose variance
    %   differs between source and the unlabelled target spectra (di-PLS,
    %   Nikzad-Langerodi et al. 2020); predict(FITTED,X) predicts target
    %   spectra. Use it when you have spectra from the new domain (another
    %   instrument, season, plant) but no reference values for them; use
    %   patworks.adaptation (e.g. DirectStandardization) when you have paired
    %   transfer samples, and PLS when there is no domain shift.
    %
    %   Options:
    %       NumComponents  - number of LVs (2)
    %       Regularization - strength of the domain penalty, >= 0 (1), in
    %                        the units of the data; 0 = PLS with each domain
    %                        centred on its own mean (compare against it)
    %       Preprocessing  - unfitted step or Pipeline fitted on the source
    %                        and applied to both domains ([] = none)
    %
    %   fit(OBJ,XSOURCE,Y,XTARGET,Metadata=S,TargetMetadata=T) takes
    %   SpectralData or matrices; pass Y=[] to use the responses of XSOURCE.
    %   predict(FITTED,X,Domain="target") centres on the target mean
    %   (default); Domain="source" predicts source-domain spectra.
    %   diagnostics(FITTED,X,Y,Domain=...) adds residuals and metrics.
    %
    %   Properties (after fit):
    %       Coef           - 1-by-p regression vector (after Preprocessing)
    %       SourceMean, TargetMean, YMean - centring per domain
    %       SourceScoreVariance, TargetScoreVariance - score variance per LV
    %                        in each domain (similar values = aligned domains)
    %       NumComponentsFitted, FittedPreprocessing
    %
    %   Notes:
    %       Predictions for the target domain use the target mean, so the
    %       target adaptation set should cover the expected response range.
    %       One response only; X is centred internally, not scaled.
    %       Guide: docs/CALIBRATION_TRANSFER.md.
    %
    %   Example:
    %       d = patworks.datasets.load("tablets");
    %       target = d.role("transfer").where("Instrument", 2);
    %       model = patworks.regression.DomainInvariantPLS(NumComponents=5);
    %       model = fit(model, d.role("calibration"), [], target);
    %       patworks.plot.predicted(model, d.role("test").where("Instrument", 2));
    %
    %   See also patworks.regression.PLS, patworks.adaptation.DirectStandardization,
    %   patworks.regression.ConsistencyRegressor

    properties (SetAccess = private)
        NumComponents = 2
        Regularization = 1
        Preprocessing = []
        FittedPreprocessing = []
        FeatureSchema = []
        SourceMean = []
        TargetMean = []
        YMean = []
        Coef = []
        SourceScoreVariance = []
        TargetScoreVariance = []
        NumComponentsFitted = 0
        NumFeaturesIn = 0
        IsFitted = false
    end

    methods
        function obj = DomainInvariantPLS(options)
            arguments
                options.NumComponents (1,1) double {mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 2
                options.Regularization (1,1) double {mustBeReal,mustBeFinite,mustBeNonnegative} = 1
                options.Preprocessing = []
            end
            if ~isempty(options.Preprocessing)
                patworks.regression.internal.validateSpectralView(options.Preprocessing);
            end
            obj.NumComponents = options.NumComponents;
            obj.Regularization = options.Regularization;
            obj.Preprocessing = options.Preprocessing;
        end

        function obj = fit(obj, Xsource, y, Xtarget, options)
            %fit - Estimate a transfer model from separate calibration sets
            arguments
                obj (1,1) patworks.regression.DomainInvariantPLS
                Xsource
                y
                Xtarget = []
                options.Metadata (1,1) struct = struct()
                options.TargetMetadata (1,1) struct = struct()
            end
            [Xsource, y, options.Metadata] = patworks.internal.unwrapData(Xsource, y, options.Metadata);
            [Xtarget, ~, options.TargetMetadata] = patworks.internal.unwrapData( ...
                Xtarget, [], options.TargetMetadata);
            if isempty(Xtarget)
                error('patworks:regression:TransferTarget', ...
                    'Pass a separate unlabeled adaptation matrix as the third fit input.');
            end
            Xsource = patworks.internal.matrix(Xsource);
            Xtarget = patworks.internal.matrix(Xtarget);
            [nSource, obj.NumFeaturesIn] = size(Xsource);
            nTarget = size(Xtarget, 1);
            if size(Xtarget, 2) ~= obj.NumFeaturesIn || min(nSource, nTarget) < 2
                error('patworks:regression:TransferData', ...
                    'Supply at least two spectra per domain and a common feature count.');
            end
            y = patworks.regression.internal.responseMatrix(y, nSource, 1);

            sourceMeta = options.Metadata;
            targetMeta = options.TargetMetadata;
            if isempty(fieldnames(targetMeta))
                targetMeta = sourceMeta;
            end

            obj.FeatureSchema = [];
            if patworks.internal.hasExplicitAxis(sourceMeta) || ...
                    patworks.internal.hasExplicitAxis(targetMeta)
                obj.FeatureSchema = patworks.io.FeatureSchema().fit(Xsource, Metadata=sourceMeta);
                Xtarget = obj.FeatureSchema.transform(Xtarget, Metadata=targetMeta);
            end

            obj.FittedPreprocessing = [];
            if ~isempty(obj.Preprocessing)
                [Xsource, obj.FittedPreprocessing] = obj.Preprocessing.fitTransform(Xsource, y, Metadata=sourceMeta);
                Xtarget = obj.FittedPreprocessing.transform(Xtarget, Metadata=targetMeta);
                if size(Xsource, 1) ~= nSource || size(Xtarget, 1) ~= nTarget || size(Xsource, 2) ~= size(Xtarget, 2)
                    error('patworks:regression:TransferPrefix', ...
                        'Preprocessing must preserve specimens and produce common feature columns.');
                end
                Xsource = patworks.internal.matrix(Xsource);
                Xtarget = patworks.internal.matrix(Xtarget);
            end

            p = size(Xsource, 2);
            if obj.NumComponents > min(nSource - 1, p)
                error('patworks:regression:TooManyComponents', ...
                    'Requested components exceed the centered source dimensions.');
            end

            obj.SourceMean = exactMean(Xsource);
            obj.TargetMean = exactMean(Xtarget);
            obj.YMean = exactMean(y);

            [slope, obj.SourceScoreVariance, obj.TargetScoreVariance] = fitDIPALS( ...
                Xsource - obj.SourceMean, Xtarget - obj.TargetMean, ...
                y - obj.YMean, obj.NumComponents, obj.Regularization);
            obj.Coef = slope.';
            obj.NumComponentsFitted = numel(obj.SourceScoreVariance);
            obj.IsFitted = true;
        end

        function y = predict(obj, X, options)
            %predict - Predict one response on the specified instrument
            arguments
                obj (1,1) patworks.regression.DomainInvariantPLS
                X
                options.Domain (1,1) string {mustBeMember(options.Domain,["target","source"])} = "target"
                options.Metadata (1,1) struct = struct()
            end
            [X, ~, options.Metadata] = patworks.internal.unwrapData(X, [], options.Metadata);
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted', 'Fit the transfer model first.');
            end
            X = patworks.internal.matrix(X);
            if size(X, 2) ~= obj.NumFeaturesIn
                error('patworks:estimator:FeatureMismatch', 'Input feature count changed.');
            end
            if ~isempty(obj.FeatureSchema)
                X = obj.FeatureSchema.transform(X, Metadata=options.Metadata);
            end
            if ~isempty(obj.FittedPreprocessing)
                X = obj.FittedPreprocessing.transform(X, Metadata=options.Metadata);
            end
            center = obj.TargetMean;
            if options.Domain == "source"
                center = obj.SourceMean;
            end
            y = (X - center) * obj.Coef.' + obj.YMean;
        end

        function data = diagnostics(obj, X, y, options)
            %diagnostics - Return predictions, response residuals, and regression metrics
            arguments
                obj (1,1) patworks.regression.DomainInvariantPLS
                X
                y = []
                options.Domain (1,1) string {mustBeMember(options.Domain,["target","source"])} = "target"
                options.Metadata (1,1) struct = struct()
            end
            [X, y, metadata] = patworks.internal.unwrapData(X, y, options.Metadata, size(obj.YMean, 2));
            prediction = obj.predict(X, Domain=options.Domain, Metadata=metadata);
            data = struct('Predictions', prediction, 'Domain', options.Domain, ...
                'Residuals', [], 'Metrics', []);
            if ~isempty(y)
                y = patworks.regression.internal.responseMatrix(y, size(prediction, 1), 1);
                data.Residuals = y - prediction;
                data.Metrics = patworks.regression.internal.predictionMetrics(y, prediction);
            end
        end
    end
end

function mu = exactMean(M)
    mu = mean(M, 1);
    fixed = all(M == M(1, :), 1);
    mu(fixed) = M(1, fixed);
end

function [slope, srcVar, tgtVar] = fitDIPALS(source, target, response, numComponents, gamma)
    [n, p] = size(source);
    m = size(target, 1);
    basis = [];
    if p > n + m && gamma > 0
        [basis, ~] = qr([source; target].', 0);
        source = source * basis;
        target = target * basis;
    end

    q = size(source, 2);
    rotations = zeros(q, numComponents);
    loadings = zeros(q, numComponents);
    slope = zeros(q, 1);
    srcVar = zeros(numComponents, 1);
    tgtVar = zeros(numComponents, 1);
    tolerance = max([m, n, p]) * eps;
    sourceNorm = norm(source, 'fro');
    targetNorm = norm(target, 'fro');
    responseNorm = norm(response);
    fitted = 0;

    for k = 1:numComponents
        covector = source.' * response;
        if norm(covector) <= tolerance * sourceNorm * responseNorm
            break
        end
        if gamma > 0
            delta = source.' * source / (n - 1) - target.' * target / (m - 1);
            [vectors, values] = eig((delta + delta.') / 2, 'vector');
            factors = 1 + gamma * (abs(values) / (response.' * response));
            covector = vectors * ((vectors.' * covector) ./ factors);
        end
        magnitude = norm(covector);
        if magnitude == 0
            break
        end

        direction = covector / magnitude;
        srcScore = source * direction;
        tgtScore = target * direction;
        if norm(srcScore) <= tolerance * sourceNorm
            break
        end

        srcEnergy = srcScore.' * srcScore;
        tgtEnergy = tgtScore.' * tgtScore;
        loading = source.' * srcScore / srcEnergy;
        yLoading = (response.' * srcScore) / srcEnergy;
        previous = 1:k-1;
        rotation = direction - rotations(:, previous) * (loadings(:, previous).' * direction);

        rotations(:, k) = rotation;
        loadings(:, k) = loading;
        slope = slope + rotation * yLoading;
        srcVar(k) = srcEnergy / (n - 1);
        tgtVar(k) = tgtEnergy / (m - 1);

        source = source - srcScore * loading.';
        response = response - srcScore * yLoading;
        if norm(tgtScore) > tolerance * targetNorm
            target = target - tgtScore * ((tgtScore.' * target) / tgtEnergy);
        end
        fitted = k;
    end

    if ~isempty(basis)
        slope = basis * slope;
    end
    srcVar = srcVar(1:fitted);
    tgtVar = tgtVar(1:fitted);
end

