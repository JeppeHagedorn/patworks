classdef SPORT
    %SPORT - Regression that combines several preprocessings of the same spectra
    %   OBJ = patworks.regression.SPORT(VIEWS,NumComponents=A) takes a cell of
    %   preprocessing views ([] for the raw spectra, or an unfitted
    %   preprocessing step or Pipeline) and one LV count per view. FITTED =
    %   fit(OBJ,X,y) fits PLS on the first view, then on each next view only
    %   what the earlier views did not explain (sequential preprocessing
    %   through orthogonalization; Roger, Biancolillo and Marini 2020);
    %   predict returns the prediction and each view's additive
    %   contribution. Use it when no single preprocessing is clearly best
    %   and you want to see what each adds; use PLS on one Pipeline when one
    %   preprocessing suffices, and MultiBlockRegressor for different
    %   measurements (blocks of variables).
    %
    %   Options:
    %       NumComponents - nonnegative LV count per view (default 1 each); 0
    %                    skips a view
    %
    %   Properties (after fit):
    %       NumComponentsFitted - LVs kept per view (fewer when a view adds nothing)
    %       Models           - fitted PLS model per view ({} when skipped)
    %       FittedViews      - fitted preprocessing per view
    %       YMean            - intercept shared by all views
    %       BlockMeans, PriorScoreCoefficients - centring and orthogonalisation
    %
    %   Methods: [y,C] = predict(FITTED,X) (C is n-by-views contributions),
    %   diagnostics(X,y) (predictions, contributions, residuals, metrics),
    %   score(X,y,SampleWeights=W) (R²). All accept Metadata=M (axis
    %   metadata for the views) and SpectralData.
    %
    %   Notes:
    %       The order of VIEWS matters: earlier views take the shared variation.
    %       Each view is centred internally and fitted with PLS(Scale=false).
    %       One response only. Filters must run along wavelengths (Dimension=2).
    %       Guide: docs/MODELS.md (combining blocks).
    %       Components (option and property) and ComponentsFitted are deprecated aliases of NumComponents and NumComponentsFitted.
    %       NumTargets (property) is a deprecated alias of NumResponses.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       views = {[], patworks.preprocessing.SNV()};      % [] = raw spectra
    %       model = fit(patworks.regression.SPORT(views, NumComponents=[2 2]), d.role("calibration"));
    %       disp(model.NumComponentsFitted)
    %       patworks.plot.predicted(model, d.role("calibration"), d.role("test"));
    %
    %   See also patworks.regression.MultiBlockRegressor, patworks.regression.PLS,
    %   patworks.Pipeline

    properties (SetAccess = private)
        Views = {}                % Unfitted preprocessing specifications
        NumComponents = []           % Requested component counts in view order
        FittedViews = {}          % Preprocessing learned from calibration
        BlockMeans = {}           % Training means in each view's units
        PriorScoreCoefficients = {} % Earlier scores to current block
        Models = {}               % Centered PLS models of residual blocks
        NumComponentsFitted = []     % Retained stable counts, including zeros
        FeatureSchema = []        % Fitted physical feature identities
        YMean = []                % Intercept common to all views
        NumFeaturesIn = 0
        NumFeaturesOut = 1
        NumResponses = 1
        IsFitted = false
    end

    methods
        function obj = SPORT(views, options)
            arguments
                views cell {mustBeVector,mustBeNonempty} = {[]}
                options.NumComponents {mustBeNumeric,mustBeReal,mustBeInteger,mustBeNonnegative,mustBeFinite} = []
                options.Components {mustBeNumeric,mustBeReal,mustBeInteger,mustBeNonnegative,mustBeFinite}   % deprecated alias of NumComponents
            end
            options = patworks.internal.deprecatedOption(options, "Components", "NumComponents", "patworks.regression.SPORT", []);
            obj.Views = reshape(views, 1, []);
            for k = 1:numel(views)
                if ~isequal(views{k}, [])
                    patworks.regression.internal.validateSpectralView(views{k});
                end
            end
            counts = options.NumComponents;
            if isempty(counts)
                counts = ones(size(obj.Views));
            end
            if ~isvector(counts) || numel(counts) ~= numel(views)
                error('patworks:regression:SPORTComponents', ...
                    'Specify one component count per preprocessing view.');
            end
            obj.NumComponents = double(reshape(counts, 1, []));
        end

        function obj = fit(obj, X, y, options)
            %fit - Calibrate ordered views on the same training specimens
            arguments
                obj (1,1) patworks.regression.SPORT
                X
                y = []
                options.Metadata (1,1) struct = struct()
            end
            [X, y, options.Metadata] = patworks.internal.unwrapData(X, y, options.Metadata);
            X = patworks.internal.matrix(X);
            [n, obj.NumFeaturesIn] = size(X);
            if n < 2
                error('patworks:regression:SPORTSamples', 'Supply at least two training specimens.');
            end
            y = patworks.regression.internal.responseMatrix(y, n, 1);

            obj.FeatureSchema = [];
            if patworks.internal.hasExplicitAxis(options.Metadata)
                obj.FeatureSchema = patworks.io.FeatureSchema().fit(X, Metadata=options.Metadata);
            end

            count = numel(obj.Views);
            obj.FittedViews = cell(1, count);
            obj.BlockMeans = cell(1, count);
            obj.PriorScoreCoefficients = cell(1, count);
            obj.Models = cell(1, count);
            obj.NumComponentsFitted = zeros(1, count);
            obj.YMean = mean(y);
            if all(y == y(1))
                obj.YMean = y(1);
            end

            residual = y - obj.YMean;
            responseFloor = n * eps * norm(residual);
            scores = zeros(n, min(n - 1, sum(obj.NumComponents)));
            used = 0;

            for k = 1:count
                if obj.NumComponents(k) == 0 || used == n - 1 || norm(residual) <= responseFloor
                    continue
                end
                block = X;
                if ~isempty(obj.Views{k})
                    [block, obj.FittedViews{k}] = obj.Views{k}.fitTransform(X, y, Metadata=options.Metadata);
                    block = patworks.internal.matrix(block);
                    if size(block, 1) ~= n
                        error('patworks:regression:SPORTViewRows', ...
                            'Every preprocessing view must preserve specimens.');
                    end
                end

                p = size(block, 2);
                if obj.NumComponents(k) > min(n - 1, p)
                    error('patworks:regression:TooManyComponents', ...
                        'Requested components exceed the centered dimensions of view %d.', k);
                end

                center = mean(block, 1);
                fixed = all(block == block(1, :), 1);
                center(fixed) = block(1, fixed);
                obj.BlockMeans{k} = center;
                block = block - center;
                blockFloor = max(n, p) * eps * norm(block, 'fro');

                previous = scores(:, 1:used);
                adjustment = previous \ block;
                obj.PriorScoreCoefficients{k} = adjustment;
                block = block - previous * adjustment;
                if norm(block, 'fro') <= blockFloor
                    continue
                end

                requested = min(obj.NumComponents(k), n - 1 - used);
                model = patworks.regression.PLS( ...
                    NumComponents=requested, Scale=false).fit(block, residual);
                retained = model.MaxStableComponents;
                if retained == 0
                    continue
                end

                obj.Models{k} = model;
                obj.NumComponentsFitted(k) = retained;
                scores(:, used + (1:retained)) = model.XScores(:, 1:retained);
                used = used + retained;
                residual = residual - model.predict(block);
            end
            obj.IsFitted = true;
        end

        function [y, contributions] = predict(obj, X, options)
            %predict - Predict using the stored centers and score projections
            arguments
                obj (1,1) patworks.regression.SPORT
                X
                options.Metadata (1,1) struct = struct()
            end
            [X, ~, options.Metadata] = patworks.internal.unwrapData(X, [], options.Metadata);
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted', 'Fit the SPORT model first.');
            end
            X = patworks.internal.matrix(X);
            if size(X, 2) ~= obj.NumFeaturesIn
                error('patworks:estimator:FeatureMismatch', 'Input feature count changed.');
            end
            if ~isempty(obj.FeatureSchema)
                X = obj.FeatureSchema.transform(X, Metadata=options.Metadata);
            end

            n = size(X, 1);
            scores = zeros(n, sum(obj.NumComponentsFitted));
            contributions = zeros(n, numel(obj.Views));
            used = 0;
            for k = find(obj.NumComponentsFitted > 0)
                block = X;
                if ~isempty(obj.FittedViews{k})
                    block = obj.FittedViews{k}.transform(X, Metadata=options.Metadata);
                end
                block = block - obj.BlockMeans{k} - scores(:, 1:used) * obj.PriorScoreCoefficients{k};
                model = obj.Models{k};
                contributions(:, k) = model.predict(block);
                retained = obj.NumComponentsFitted(k);
                nextScores = model.transform(block);
                scores(:, used + (1:retained)) = nextScores(:, 1:retained);
                used = used + retained;
            end
            y = obj.YMean + sum(contributions, 2);
        end

        function data = diagnostics(obj, X, y, options)
            %diagnostics - Return predictions, per-view contributions, residuals, and metrics
            arguments
                obj (1,1) patworks.regression.SPORT
                X
                y = []
                options.Metadata (1,1) struct = struct()
            end
            [X, y, metadata] = patworks.internal.unwrapData(X, y, options.Metadata, obj.NumResponses);
            [prediction, contributions] = obj.predict(X, Metadata=metadata);
            data = struct('Predictions', prediction, 'Contributions', contributions, ...
                'Residuals', [], 'Metrics', []);
            if ~isempty(y)
                y = patworks.regression.internal.responseMatrix(y, size(prediction, 1), 1);
                data.Residuals = y - prediction;
                data.Metrics = patworks.regression.internal.predictionMetrics(y, prediction);
            end
        end

        function value = score(obj, X, y, options)
            %score - Calculate R-squared on independent predictions
            arguments
                obj
                X
                y = []
                options.Metadata (1,1) struct = struct()
                options.SampleWeights = []
            end
            [X, y, metadata] = patworks.internal.unwrapData(X, y, options.Metadata, obj.NumResponses);
            if isempty(y)
                error('patworks:estimator:MissingResponses', ['Supply responses Y (or a SpectralData ' ...
                    'whose responses are finite and match the model''s response count).']);
            end
            prediction = obj.predict(X, Metadata=metadata);
            y = patworks.regression.internal.responseMatrix(y, size(prediction, 1), 1);
            value = patworks.metrics.r2(y, prediction, ...
                SampleWeights=options.SampleWeights, VectorAsSamples=false);
        end
    end

    properties (Dependent, Hidden, SetAccess = private)
        Components % deprecated: use NumComponents
    end

    methods
        function value = get.Components(obj)
            value = obj.NumComponents;
        end

        function obj = set.Components(obj, value)
            % Lets objects saved before the rename load their value.
            obj.NumComponents = value;
        end
    end

    properties (Dependent, Hidden, SetAccess = private)
        ComponentsFitted % deprecated: use NumComponentsFitted
    end

    methods
        function value = get.ComponentsFitted(obj)
            value = obj.NumComponentsFitted;
        end

        function obj = set.ComponentsFitted(obj, value)
            % Lets objects saved before the rename load their value.
            obj.NumComponentsFitted = value;
        end
    end

    properties (Dependent, Hidden, SetAccess = private)
        NumTargets % deprecated: use NumResponses
    end

    methods
        function value = get.NumTargets(obj)
            value = obj.NumResponses;
        end

        function obj = set.NumTargets(obj, value)
            % Lets objects saved before the rename load their value.
            obj.NumResponses = value;
        end
    end
end
