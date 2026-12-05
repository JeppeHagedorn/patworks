classdef StudentizedResiduals < patworks.outliers.internal.ModelResiduals
    %StudentizedResiduals - Calculate signed batch-local prediction residuals
    %   OBJ = StudentizedResiduals(MODEL, Confidence=0.95) calibrates an
    %   empirical percentile threshold on signed internally studentized
    %   residuals around a fitted PLS regression or numeric-label PLSDA.
    %
    %   See also Leverage, QResiduals

    methods
        function obj = StudentizedResiduals(model, options)
            arguments
                model
                options.Confidence (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, ...
                    mustBeGreaterThan(options.Confidence, 0), ...
                    mustBeLessThan(options.Confidence, 1)} = 0.95
            end
            obj@patworks.outliers.internal.ModelResiduals(model, options.Confidence);
        end
    end

    methods (Access = protected)
        function obj = fitResidualsCore(obj, X, y)
            if patworks.outliers.internal.modelKind(obj.Estimator) ~= "pls"
                error('patworks:outliers:ContinuousPLSRequired', ...
                    'StudentizedResiduals requires continuous-response PLS regression.');
            end
            values = obj.computeResidualsCore(X, y);
            obj.CriticalValue = patworks.outliers.internal.linearPercentile( ...
                values, obj.Confidence);
        end

        function values = computeResidualsCore(obj, X, y)
            if isempty(y)
                error('patworks:outliers:MissingResponses', ...
                    'Studentized residuals require response values Y.');
            end
            predictions = obj.Estimator.predict(X);
            validObserved = isnumeric(y) && isreal(y);
            validPredicted = isnumeric(predictions) || islogical(predictions);
            if ~validObserved || ~validPredicted
                error('patworks:outliers:NumericResponsesRequired', ...
                    'StudentizedResiduals requires numeric observed responses and numeric predictions; string class labels cannot be subtracted.');
            end

            nBatch = size(X, 1);
            if isa(obj.Estimator, 'patworks.classification.PLSDA')
                y = patworks.regression.internal.responseMatrix(y, nBatch);
            else
                y = patworks.regression.internal.responseMatrix( ...
                    y, nBatch, obj.Estimator.NumTargets);
            end

            residual = y - double(predictions);
            leverage = patworks.outliers.internal.leverage(X, obj.Estimator);
            dof = nBatch - obj.NumComponents;
            spread = patworks.outliers.internal.realSqrt(sum(residual.^2, 1) / dof);
            rowScale = patworks.outliers.internal.realSqrt(1 - leverage);
            standardized = residual ./ (spread .* rowScale);
            values = reshape(standardized.', [], 1);
        end
    end
end
