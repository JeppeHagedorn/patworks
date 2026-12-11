classdef StudentizedResiduals < patworks.outliers.internal.ModelResiduals
    %StudentizedResiduals - Flag samples with large prediction errors in a PLS model
    %   OBJ = patworks.outliers.StudentizedResiduals(MODEL) wraps a fitted PLS
    %   regression (or a Pipeline ending in one); FITTED = fit(OBJ,XCAL,YCAL)
    %   sets the limit at a percentile of the calibration values and
    %   predict(FITTED,X,Y) returns 1 or -1. Each residual y - yhat is divided
    %   by the calibration residual SD s = sqrt(SSE/(n-A-1)) and by a
    %   leverage term, so samples with high leverage are not hidden. Use it
    %   to find suspect reference values; use QResiduals for spectral
    %   outliers and CooksDistance for samples that pull the regression.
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
    %   Options of predictResiduals and predict:
    %       Workset    - true: the rows of X are calibration rows (false)
    %       Validate   - check the number of variables (true)
    %       Metadata   - metadata for the pipeline prefix (struct())
    %
    %   Properties (after fit):
    %       CriticalValue - the empirical limit on the signed residual
    %       CalibrationRows, CalibrationSpread (s per response),
    %       CalibrationScoreMean, CalibrationGram - the calibration statistics
    %       NumComponents, NumSamples, Estimator, Preprocessing, IsFitted
    %
    %   Methods: predict (1 / -1 labels), predictResiduals and scoreSamples
    %   (studentized residuals), fit, fitPredict, fitPredictResiduals.
    %
    %   Notes:
    %       With h = 1/n + (t - tbar)*inv(Tc'*Tc)*(t - tbar)', where Tc are the
    %       centred calibration scores, tbar their mean and n the calibration
    %       rows (the intercept counts as a parameter, Cook & Weisberg 1982):
    %       - calibration (workset) rows: e/(s*sqrt(1 - h)), the internally
    %         studentized residual; used by fitPredict, fitPredictResiduals
    %         and by predictResiduals/predict with Workset=true;
    %       - new samples (default): e/(s*sqrt(1 + h)), the residual over its
    %         prediction SD, as in the OLS prediction interval; it is finite
    %         however far the sample lies, and grows with its error.
    %       Rows are not recognised by content: pass Workset=true for
    %       calibration rows. Up to 0.20 every batch used its own SD with
    %       n-A and its own uncentred T'T without 1/n. For PLS, T depends on
    %       y, so s is still somewhat optimistic (an approximation, as in
    %       Martens & Naes 1989).
    %       The values are signed and the limit is one-sided: only large
    %       positive residuals (y above the prediction) are flagged; use
    %       abs(predictResiduals(...)) for both sides. With several
    %       responses the values are ordered sample by sample.
    %       Limit is the same as CriticalValue.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       model = fit(patworks.regression.PLS(NumComponents=4), cal);
    %       detector = fit(patworks.outliers.StudentizedResiduals(model), cal);
    %       r = predictResiduals(detector, d.role("test"));
    %       [~, worst] = max(abs(r));
    %       fprintf("Largest |studentized residual| %.2f at test sample %d\n", abs(r(worst)), worst);
    %
    %   See also patworks.outliers.Leverage, patworks.outliers.QResiduals,
    %   patworks.outliers.CooksDistance, patworks.plot.predicted

    properties (SetAccess = private)
        CalibrationRows = []
        CalibrationSpread = []
        CalibrationScoreMean = []
        CalibrationGram = []
    end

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

        function values = predictResiduals(obj, X, y, options)
            %predictResiduals - Studentized residuals without changing the fit
            %   V = predictResiduals(OBJ,X,Y) treats the rows as new samples:
            %   e/(s*sqrt(1+h)). V = predictResiduals(OBJ,X,Y,Workset=true)
            %   treats them as calibration rows: e/(s*sqrt(1-h)). Validate
            %   (check the width, true) and Metadata (for the pipeline
            %   prefix) are as in the other detectors.
            arguments
                obj (1,1) patworks.outliers.StudentizedResiduals
                X
                y = []
                options.Validate (1,1) {mustBeA(options.Validate, 'logical')} = true
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
                options.Workset (1,1) {mustBeA(options.Workset, 'logical')} = false
            end
            [X, y, options.Metadata] = patworks.internal.unwrapData(X, y, options.Metadata);
            obj.requireFitted();
            if options.Validate
                X = patworks.internal.matrix(X);
                if size(X, 2) ~= obj.NumFeaturesIn
                    error('patworks:estimator:FeatureMismatch', ...
                        'Expected %d raw variables, received %d.', ...
                        obj.NumFeaturesIn, size(X, 2));
                end
            end
            X = patworks.outliers.internal.applyPrefix( ...
                X, obj.Preprocessing, options.Metadata);
            values = obj.studentize(X, y, options.Workset);
        end

        function labels = predict(obj, X, y, options)
            %PREDICT - Return -1 above the limit and 1 otherwise
            %   LABELS = predict(OBJ,X,Y,Workset=true) labels calibration rows
            %   (see predictResiduals).
            arguments
                obj (1,1) patworks.outliers.StudentizedResiduals
                X
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
                options.Workset (1,1) {mustBeA(options.Workset, 'logical')} = false
            end
            values = obj.predictResiduals(X, y, Metadata=options.Metadata, ...
                Workset=options.Workset);
            labels = ones(size(values));
            labels(values > obj.CriticalValue) = -1;
        end

        function [values, obj] = fitPredictResiduals(obj, X, y, options)
            %fitPredictResiduals - Fit on XCAL, YCAL and return their workset values
            arguments
                obj (1,1) patworks.outliers.StudentizedResiduals
                X
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
            end
            obj = obj.fit(X, y, Metadata=options.Metadata);
            values = obj.predictResiduals(X, y, Metadata=options.Metadata, Workset=true);
        end

        function [labels, obj] = fitPredict(obj, X, y, options)
            %fitPredict - Fit on XCAL, YCAL and label their rows as the workset
            arguments
                obj (1,1) patworks.outliers.StudentizedResiduals
                X
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
            end
            obj = obj.fit(X, y, Metadata=options.Metadata);
            labels = obj.predict(X, y, Metadata=options.Metadata, Workset=true);
        end
    end

    methods (Access = protected)
        function obj = fitResidualsCore(obj, X, y)
            if patworks.outliers.internal.modelKind(obj.Estimator) ~= "pls"
                error('patworks:outliers:ContinuousPLSRequired', ...
                    'StudentizedResiduals requires continuous-response PLS regression.');
            end
            [residual, scores] = obj.residualsAndScores(X, y);
            n = size(X, 1);
            obj.CalibrationRows = n;
            obj.CalibrationScoreMean = mean(scores, 1);
            centred = scores - obj.CalibrationScoreMean;
            gram = centred.'*centred;
            if isempty(gram) || rcond(gram) == 0
                error('patworks:outliers:SingularScores', ...
                    'The calibration score Gram matrix is singular.');
            end
            obj.CalibrationGram = gram;
            degrees = n - obj.NumComponents - 1;
            if degrees > 0
                obj.CalibrationSpread = sqrt(sum(residual.^2, 1) / degrees);
            else
                obj.CalibrationSpread = NaN(1, size(residual, 2));
            end
            values = obj.studentize(X, y, true);
            obj.CriticalValue = patworks.outliers.internal.linearPercentile( ...
                values, obj.Confidence);
        end

        function values = computeResidualsCore(obj, X, y)
            values = obj.studentize(X, y, false);
        end

        function values = studentize(obj, X, y, workset)
            [residual, scores] = obj.residualsAndScores(X, y);
            centred = scores - obj.CalibrationScoreMean;
            leverage = 1/obj.CalibrationRows + ...
                sum((centred/obj.CalibrationGram).*centred, 2);
            if workset
                rowScale = patworks.outliers.internal.realSqrt(1 - leverage);
            else
                rowScale = sqrt(1 + leverage);
            end
            standardized = residual ./ (obj.CalibrationSpread .* rowScale);
            values = reshape(standardized.', [], 1);
        end

        function [residual, scores] = residualsAndScores(obj, X, y)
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
            scores = double(obj.Estimator.transform(X));
        end
    end
end
