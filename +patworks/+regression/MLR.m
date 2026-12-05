classdef MLR < patworks.regression.internal.LinearRegressor
    %MLR - Fit native multiple linear regression with a rank-aware SVD
    %   OBJ = MLR() creates an unfitted value estimator. FIT(OBJ,X,Y)
    %   learns only the supplied rows; PREDICT applies calibrated coefficients.
    %   Responses may have multiple columns.
    %
    %   OBJ = MLR(FitIntercept=false,Scale=true,NJobs=J) controls fitted
    %   centering, predictor scaling, and parallel prediction chunks.
    %   Rank-deficient designs use the minimum-norm SVD solution following
    %   Golub and Reinsch (1970).
    %
    %   See also patworks.regression.PCR, patworks.Pipeline

    methods
        function obj = MLR(options)
            arguments
                options.FitIntercept (1,1) {mustBeA(options.FitIntercept,'logical')} = true
                options.Scale (1,1) {mustBeA(options.Scale,'logical')} = false
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
            end
            obj@patworks.regression.internal.LinearRegressor( ...
                options.FitIntercept, options.Scale, options.NJobs);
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
            [B, obj.Rank] = patworks.regression.internal.linearSolve(Z, Yc);
            obj = obj.finalizeCalibration(B, obj.NumTargets);
        end
    end
end
