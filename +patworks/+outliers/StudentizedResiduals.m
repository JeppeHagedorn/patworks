classdef StudentizedResiduals < patworks.outliers.internal.ModelResiduals
    %StudentizedResiduals - Flag samples with large prediction errors in a PLS model
    %   OBJ = patworks.outliers.StudentizedResiduals(MODEL) wraps a fitted PLS
    %   regression (or a Pipeline ending in one); FITTED = fit(OBJ,XCAL,YCAL)
    %   sets the limit at a percentile of the calibration values and
    %   predict(FITTED,X,Y) returns 1 or -1. Each residual y - yhat is divided
    %   by the residual SD of the batch, sqrt(SSE/(n-A-1)), and by
    %   sqrt(1 - h), h = 1/n + score leverage, so samples with high leverage
    %   are not hidden. Use it to find suspect reference
    %   values; use QResiduals for spectral outliers and CooksDistance for
    %   samples that pull the regression.
    %
    %   Inputs:
    %       MODEL      - fitted PLS (continuous responses) or a Pipeline ending
    %                    in one; it is not refitted
    %       XCAL, YCAL - calibration spectra and numeric responses, or
    %                    SpectralData holding both
    %
    %   Options:
    %       Confidence - percentile of the calibration values used as the
    %                    limit, in (0,1) (0.95)
    %
    %   Properties (after fit):
    %       CriticalValue - the empirical limit on the signed residual
    %       NumComponents, NumSamples, Estimator, Preprocessing, IsFitted
    %
    %   Methods: predict (1 / -1 labels), predictResiduals and scoreSamples
    %   (studentized residuals), fit, fitPredict, fitPredictResiduals.
    %
    %   Notes:
    %       The values are signed and the limit is one-sided: only large
    %       positive residuals (y above the prediction) are flagged; use
    %       abs(predictResiduals(...)) for both sides. The SD and leverage come
    %       from the batch you pass, not from the calibration set: n is its
    %       number of rows and the score leverage uses its own T'T. The
    %       intercept counts as a parameter (internally studentized residual
    %       of a centred regression, Cook & Weisberg 1982); up to 0.20 it
    %       did not, which made values too large by about sqrt((n-A)/(n-A-1))
    %       and hid high-leverage samples. With several
    %       responses the values are ordered sample by sample.
    %       fitPredict(OBJ,X,Y) fits on X and Y and labels the same samples.
    %       Limit is the same as CriticalValue.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       model = fit(patworks.regression.PLS(NumComponents=4), cal);
    %       detector = fit(patworks.outliers.StudentizedResiduals(model), cal);
    %       r = predictResiduals(detector, cal);
    %       [~, worst] = max(abs(r));
    %       fprintf("Largest |studentized residual| %.2f at sample %d\n", abs(r(worst)), worst);
    %
    %   See also patworks.outliers.Leverage, patworks.outliers.QResiduals,
    %   patworks.outliers.CooksDistance, patworks.plot.predicted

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
                    y, nBatch, obj.Estimator.NumResponses);
            end

            residual = y - double(predictions);
            % PLS centres X and y, so the fit spends one degree of freedom
            % on the intercept: h = 1/n + t*inv(T'T)*t' and s^2 = SSE/(n-A-1)
            % (Cook & Weisberg 1982; Martens & Naes 1989). Up to 0.20 the
            % 1/n term and the -1 were missing.
            leverage = 1/nBatch + patworks.outliers.internal.leverage(X, obj.Estimator);
            dof = nBatch - obj.NumComponents - 1;
            spread = patworks.outliers.internal.realSqrt(sum(residual.^2, 1) / dof);
            rowScale = patworks.outliers.internal.realSqrt(1 - leverage);
            standardized = residual ./ (spread .* rowScale);
            values = reshape(standardized.', [], 1);
        end
    end
end
