classdef PCR < patworks.regression.internal.LinearRegressor
    %PCR - Fit native principal component regression with an economy SVD
    %   OBJ = PCR() creates an unfitted value estimator. FIT(OBJ,X,Y)
    %   regresses responses on the leading NumComponents calibration score
    %   columns; PREDICT applies calibrated original-unit coefficients.
    %
    %   OBJ = PCR(NumComponents=A,FitIntercept=false,Scale=true,NJobs=J)
    %   configures the retained component count, centering/scaling, and
    %   parallel prediction chunks following Jolliffe (1982).
    %
    %   See also patworks.regression.MLR, patworks.Pipeline

    properties (SetAccess = private)
        NumComponents = 2
        NumComponentsFitted = 0
        XLoadings = []
        XScores = []
        ExplainedVariance = []
        ExplainedVarianceRatio = []
        ScoreCoefficients = []
    end

    methods
        function obj = PCR(options)
            arguments
                options.NumComponents (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 2
                options.FitIntercept (1,1) {mustBeA(options.FitIntercept,'logical')} = true
                options.Scale (1,1) {mustBeA(options.Scale,'logical')} = false
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
            end
            obj@patworks.regression.internal.LinearRegressor( ...
                options.FitIntercept, options.Scale, options.NJobs);
            obj.NumComponents = double(options.NumComponents);
        end

        function obj = fit(obj, X, Y, options)
            %FIT - Learn original-unit coefficients from calibration rows
            %   FITTED = FIT(OBJ,X,Y) replaces previous fitted state.
            %   FITTED = FIT(...,Metadata=M) accepts pipeline metadata.
            %
            %   See also predict, diagnostics
            arguments
                obj
                X
                Y = []
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            [X, Y] = patworks.internal.unwrapData(X, Y);
            [obj, Z, Yc] = obj.prepareCalibration(X, Y);
            [U, S, V] = svd(Z, 'econ');
            singular = diag(S);
            obj.Rank = nnz(singular > max(size(Z)) * eps(max(singular)));
            if obj.NumComponents > obj.Rank
                error('patworks:regression:TooManyComponents', ...
                    'NumComponents exceeds numerical predictor rank.');
            end

            a = obj.NumComponents;
            sRetained = singular(1:a);
            obj.NumComponentsFitted = a;
            obj.XLoadings = V(:, 1:a);
            obj.XScores = U(:, 1:a) .* sRetained.';
            obj.ScoreCoefficients = (U(:, 1:a).' * Yc) ./ sRetained;
            obj.ExplainedVariance = sRetained.^2 / (obj.NumSamples - 1);
            obj.ExplainedVarianceRatio = sRetained.^2 / sum(singular.^2);

            B = obj.XLoadings * obj.ScoreCoefficients;
            obj = obj.finalizeCalibration(B, a);
        end

        function T = transform(obj, X, options)
            %TRANSFORM - Project samples on calibration components
            %   T = TRANSFORM(OBJ,X) applies fitted centering and scaling.
            %
            %   See also fit, predict
            arguments
                obj
                X
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct() %#ok<INUSA>
            end
            X = patworks.internal.unwrapData(X);
            X = obj.validatePredictors(X);
            T = ((X - obj.XMean) ./ obj.XScale) * obj.XLoadings;
        end

        function [T, obj] = fitTransform(obj, X, Y, options)
            %fitTransform - Fit a value model and return calibration scores
            %   [T,FITTED] = fitTransform(OBJ,X,Y) also returns fitted state.
            %
            %   See also fit, transform
            arguments
                obj
                X
                Y = []
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
            end
            [X, Y, metadata] = patworks.internal.unwrapData(X, Y, options.Metadata);
            obj = obj.fit(X, Y, Metadata=metadata);
            T = obj.XScores;
        end
    end
end
