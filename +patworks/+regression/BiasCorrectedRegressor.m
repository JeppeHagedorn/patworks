classdef BiasCorrectedRegressor
    %BiasCorrectedRegressor - Correct a fitted model's predictions for slope and bias
    %   OBJ = patworks.regression.BiasCorrectedRegressor(MODEL) wraps a fitted
    %   regressor or Pipeline. FITTED = fit(OBJ,X,Y) predicts reference
    %   samples X with MODEL (not refitted), fits the line
    %   prediction = Intercept + Slope*reference per response, and
    %   predict(FITTED,XNEW) returns (MODEL prediction - Intercept)/Slope.
    %   Use it when a calibration moves to another instrument, batch of
    %   raw material or season and a few new reference samples show a
    %   constant or proportional offset; use DomainInvariantPLS or
    %   patworks.adaptation when the spectra themselves change shape.
    %
    %   Options:
    %       UseSlope      - fit slope and bias (true); false fits bias only
    %       Method        - "least-squares" (default) or "robust" (bisquare
    %                       reweighting, resists a wrong reference value)
    %       MinSamples    - warn when the slope rests on fewer samples (3)
    %       MaxIterations - robust reweighting iterations (100)
    %       Tolerance     - robust convergence tolerance (1e-10)
    %   fit(FITTED,X,Y,Input="predictions") takes MODEL predictions in X
    %   instead of spectra (default Input="predictors"); Metadata=M is
    %   passed to MODEL.
    %
    %   Properties (after fit):
    %       Intercept, Slope - 1-by-q correction per response
    %       Statistics       - Weights, Residuals, CalibrationRMSEBefore and
    %                          CalibrationRMSEAfter, UsedSlope, Iterations,
    %                          Converged
    %       Model            - the wrapped model, unchanged
    %
    %   Methods: predict, diagnostics(X,Y) (predictions, residuals,
    %   metrics), score(X,Y,SampleWeights=W) (R²). All accept SpectralData.
    %
    %   Notes:
    %       Fit the correction on samples not used to fit MODEL, and validate
    %       on yet other samples; CalibrationRMSEAfter is optimistic.
    %       A response whose references are all equal gets a bias only.
    %       NumTargets (property) is a deprecated alias of NumResponses.
    %
    %   Example:
    %       d = patworks.datasets.load("tablets");
    %       pls = fit(patworks.regression.PLS(NumComponents=5), d.role("calibration"));
    %       model = fit(patworks.regression.BiasCorrectedRegressor(pls), d.role("transfer").where("Instrument", 2));
    %       disp([model.Intercept, model.Slope])
    %       patworks.plot.predicted(model, d.role("test").where("Instrument", 2));
    %
    %   See also patworks.regression.correctBias, patworks.regression.DomainInvariantPLS,
    %   patworks.adaptation.DirectStandardization

    properties (SetAccess = private)
        Model
        UseSlope = true
        Method = "least-squares"
        MinSamples = 3
        MaxIterations = 100
        Tolerance = 1e-10
        IsFitted = false
        NumFeaturesIn = 0
        NumResponses = 0
        NumSamples = 0
        Intercept = []
        Slope = []
        Statistics = struct()
    end

    methods
        function obj = BiasCorrectedRegressor(model, options)
            arguments
                model
                options.UseSlope (1,1) {mustBeA(options.UseSlope,'logical')} = true
                options.Method {mustBeTextScalar,mustBeMember(options.Method,["least-squares","robust"])} = "least-squares"
                options.MinSamples (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 3
                options.MaxIterations (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 100
                options.Tolerance (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = 1e-10
            end
            if ~isobject(model) || ~isscalar(model) || isa(model, 'handle') || ...
                    ~isprop(model, 'IsFitted') || ~model.IsFitted || ...
                    ~ismethod(model, 'predict') || ~isprop(model, 'NumFeaturesIn')
                error('patworks:regression:BiasModel', ...
                    'Supply a fitted scalar value regression estimator or complete Pipeline.');
            end
            terminal = model;
            while isa(terminal, 'patworks.Pipeline')
                terminal = terminal.Steps{end};
            end
            if startsWith(string(class(terminal)), "patworks.classification.") || ...
                    (isprop(terminal, 'Task') && string(terminal.Task) == "classification")
                error('patworks:regression:BiasModel', ...
                    'Class labels are not continuous regression responses.');
            end
            obj.Model = model;
            obj.UseSlope = options.UseSlope;
            obj.Method = string(options.Method);
            obj.MinSamples = double(options.MinSamples);
            obj.MaxIterations = double(options.MaxIterations);
            obj.Tolerance = double(options.Tolerance);
            obj.NumFeaturesIn = model.NumFeaturesIn;
        end

        function obj = fit(obj, X, Y, options)
            %FIT - Estimate output correction while retaining the original calibration
            arguments
                obj (1,1) {mustBeA(obj,'patworks.regression.BiasCorrectedRegressor')}
                X {patworks.internal.mustBeDataInput}
                Y = []
                options.Input {mustBeTextScalar,mustBeMember(options.Input,["predictors","predictions"])} = "predictors"
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
            end
            [X, Y, options.Metadata] = patworks.internal.unwrapData(X, Y, options.Metadata);
            mustBeFinite(X);
            if isempty(Y)
                error('patworks:estimator:MissingResponses', ['Supply responses Y (or a SpectralData ' ...
                    'whose responses are finite and match the model''s response count).']);
            end
            mustBeNumeric(Y);
            mustBeReal(Y);
            mustBeFinite(Y);
            X = patworks.internal.matrix(X);
            if isvector(Y) && numel(Y) == size(X, 1)
                Y = Y(:);   % a row of references, one per sample, as in the other regressors
            end
            Y = patworks.internal.matrix(Y);
            if options.Input == "predictors"
                prediction = predict(obj.Model, X, Metadata=options.Metadata);
            else
                prediction = X;
            end
            prediction = patworks.internal.matrix(prediction);
            if ~isequal(size(prediction), size(Y))
                error('patworks:regression:BiasResponses', ...
                    'Predictions and references must have identical samples-by-responses sizes.');
            end

            [n, q] = size(Y);
            intercept = zeros(1, q);
            slope = ones(1, q);
            weights = ones(n, q);
            iterations = zeros(1, q);
            converged = true(1, q);
            usedSlope = false(1, q);

            for column = 1:q
                truth = Y(:, column);
                pred = prediction(:, column);
                if obj.UseSlope && any(truth ~= truth(1)) && n > 1   % mean(truth) of a constant can be off by round-off
                    if n < obj.MinSamples
                        warning('patworks:regression:BiasFewSamples', ...
                            'Slope correction uses only %d samples.', n);
                    end
                    [intercept(column), slope(column), weights(:, column), ...
                        iterations(column), converged(column)] = ...
                        fitLine(truth, pred, obj.Method, obj.MaxIterations, obj.Tolerance);
                    usedSlope(column) = true;
                elseif obj.Method == "robust"
                    [intercept(column), weights(:, column), ...
                        iterations(column), converged(column)] = ...
                        fitLocation(pred - truth, obj.MaxIterations, obj.Tolerance);
                else
                    intercept(column) = mean(pred - truth);
                end
            end

            if any(slope == 0 | ~isfinite(slope))
                error('patworks:regression:BiasDegenerateSlope', ...
                    'A zero or nonfinite fitted slope cannot define an inverse correction.');
            end
            corrected = (prediction - intercept) ./ slope;
            if any(~isfinite(corrected), 'all')
                error('patworks:regression:BiasOverflow', 'The correction is numerically undefined.');
            end

            obj.Intercept = intercept;
            obj.Slope = slope;
            obj.NumResponses = q;
            obj.NumSamples = n;
            obj.IsFitted = true;
            obj.Statistics = struct('Intercept', intercept, 'Slope', slope, 'Weights', weights, ...
                'Residuals', prediction - (Y .* slope + intercept), ...
                'CalibrationRMSEBefore', sqrt(mean((prediction - Y).^2, 1)), ...
                'CalibrationRMSEAfter', sqrt(mean((corrected - Y).^2, 1)), ...
                'NumSamples', n, 'UsedSlope', usedSlope, 'Method', string(obj.Method), ...
                'Input', string(options.Input), 'Iterations', iterations, 'Converged', converged, ...
                'Interpretation', "Correction calibration statistics; independent validation requires separate samples");
        end

        function prediction = predict(obj, X, options)
            %PREDICT - Apply base-model predictions and output correction
            arguments
                obj (1,1) {mustBeA(obj,'patworks.regression.BiasCorrectedRegressor')}
                X {patworks.internal.mustBeDataInput}
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
            end
            [X, ~, options.Metadata] = patworks.internal.unwrapData(X, [], options.Metadata);
            mustBeFinite(X);
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted', 'Fit the correction using separate reference samples.');
            end
            raw = patworks.internal.matrix(predict(obj.Model, X, Metadata=options.Metadata));
            if size(raw, 2) ~= obj.NumResponses
                error('patworks:regression:BiasResponses', 'The base response width changed.');
            end
            prediction = (raw - obj.Intercept) ./ obj.Slope;
            if any(~isfinite(prediction), 'all')
                error('patworks:regression:BiasOverflow', 'Corrected predictions are not finite.');
            end
        end

        function data = diagnostics(obj, X, Y, options)
            %DIAGNOSTICS - Return corrected predictions, residuals, and regression metrics
            arguments
                obj (1,1) {mustBeA(obj,'patworks.regression.BiasCorrectedRegressor')}
                X
                Y = []
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
            end
            [X, Y, metadata] = patworks.internal.unwrapData(X, Y, options.Metadata, obj.NumResponses);
            prediction = obj.predict(X, Metadata=metadata);
            data = struct('Predictions', prediction, 'Residuals', [], 'Metrics', []);
            if ~isempty(Y)
                Y = patworks.regression.internal.responseMatrix(Y, size(prediction, 1), size(prediction, 2));
                data.Residuals = Y - prediction;
                data.Metrics = patworks.regression.internal.predictionMetrics(Y, prediction);
            end
        end

        function value = score(obj, X, Y, options)
            %SCORE - Evaluate corrected predictions with response R-squared
            arguments
                obj (1,1) {mustBeA(obj,'patworks.regression.BiasCorrectedRegressor')}
                X
                Y = []
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
                options.SampleWeights = []
            end
            [X, Y, metadata] = patworks.internal.unwrapData(X, Y, options.Metadata, obj.NumResponses);
            if isempty(Y)
                error('patworks:estimator:MissingResponses', ['Supply responses Y (or a SpectralData ' ...
                    'whose responses are finite and match the model''s response count).']);
            end
            prediction = obj.predict(X, Metadata=metadata);
            Y = patworks.regression.internal.responseMatrix(Y, size(prediction, 1), size(prediction, 2));
            value = patworks.metrics.r2(Y, prediction, ...
                SampleWeights=options.SampleWeights, VectorAsSamples=false);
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

function weights = bisquareWeights(residual, roundoff, minSupport)
    centered = abs(residual - median(residual));
    spread = median(centered) / 0.6744897501960817;
    if spread <= roundoff
        weights = double(centered <= roundoff);
        if nnz(weights) < minSupport
            weights = ones(size(residual));
        end
    else
        u = residual / (4.685 * spread);
        weights = (abs(u) < 1) .* (1 - u.^2).^2;
    end
end

function [location, weights, iterations, converged] = fitLocation(values, maxIterations, tolerance)
    location = median(values);
    weights = ones(size(values));
    converged = false;
    roundoff = 32 * eps(max(abs(values)));
    for iterations = 1:double(maxIterations)
        residual = values - location;
        weights = bisquareWeights(residual, roundoff, 0);
        total = sum(weights);
        if total == 0
            break
        end
        change = sum(weights .* residual) / total;
        next = location + change;
        if abs(change) <= tolerance * max(abs(location), realmin) || next == location
            location = next;
            converged = true;
            break
        end
        location = next;
    end
end

function [intercept, slope, weights, iterations, converged] = fitLine(x, y, method, maxIterations, tolerance)
    xm = mean(x);
    ym = mean(y);
    xc = x - xm;
    scale = norm(xc);
    yc = y - ym;
    design = [ones(numel(x), 1), xc / scale];
    coef = design \ yc;
    weights = ones(size(x));
    iterations = 0;
    converged = true;

    if method == "robust"
        converged = false;
        roundoff = 32 * eps(max(abs(y)));
        for iterations = 1:double(maxIterations)
            residual = yc - design * coef;
            weights = bisquareWeights(residual, roundoff, 2);
            if nnz(weights) <= 1
                break
            end
            sqrtW = sqrt(weights);
            weighted = design .* sqrtW;
            if rank(weighted) < 2
                break
            end
            next = weighted \ (yc .* sqrtW);
            if norm(next - coef) <= tolerance * max(norm(coef), realmin)
                coef = next;
                converged = true;
                break
            end
            coef = next;
        end
    end

    slope = coef(2) / scale;
    intercept = ym + coef(1) - slope * xm;
end
