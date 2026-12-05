classdef Leverage < patworks.outliers.internal.ModelResiduals
    %Leverage - Calculate batch-local latent score leverages
    %   OBJ = Leverage(MODEL, Confidence=0.95) calibrates an empirical
    %   percentile threshold on batch-local score leverages.
    %
    %   See also HotellingT2, StudentizedResiduals

    methods
        function obj = Leverage(model, options)
            arguments
                model
                options.Confidence (1,1) {mustBeNumeric,mustBeReal,mustBeFinite, ...
                    mustBeGreaterThan(options.Confidence,0), ...
                    mustBeLessThan(options.Confidence,1)} = 0.95
            end
            obj@patworks.outliers.internal.ModelResiduals(model,options.Confidence);
        end
    end

    methods (Access = protected)
        function obj = fitResidualsCore(obj, X, ~)
            values = patworks.outliers.internal.leverage(X,obj.Estimator);
            obj.CriticalValue = patworks.outliers.internal.linearPercentile( ...
                values,obj.Confidence);
        end

        function values = computeResidualsCore(obj, X, ~)
            values = patworks.outliers.internal.leverage(X,obj.Estimator);
        end
    end
end
