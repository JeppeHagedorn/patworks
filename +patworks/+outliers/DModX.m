classdef DModX < patworks.outliers.internal.ModelResiduals
    %DModX - Flag samples far from a PCA or PLS model (normalised residual SD)
    %   OBJ = patworks.outliers.DModX(MODEL) wraps a fitted model;
    %   FITTED = fit(OBJ,XCAL) sets an F-based limit and predict(FITTED,X)
    %   returns 1 (inside) or -1 (above the limit). DModX is the residual
    %   standard deviation of a sample divided by the pooled residual SD of the
    %   calibration set, so about 1 is a typical calibration sample. Use it when
    %   you want a residual on a fixed scale with an F limit; use QResiduals
    %   for the plain sum of squared residuals.
    %
    %   Inputs:
    %       MODEL - fitted PCA, RotatedPCA, SparsePCA, PLS, RotatedPredictor,
    %               or a fitted Pipeline ending in one; it is not refitted
    %       XCAL  - calibration spectra (matrix or SpectralData) in raw units
    %
    %   Options:
    %       Confidence   - confidence level of the limit, in (0,1) (0.95)
    %       MeanCentered - the model was mean centred, so one more degree of
    %                      freedom is used up (true)
    %
    %   Properties (after fit):
    %       CriticalValue - limit, sqrt(F(Confidence; P-A, (N-A-A0)*(P-A)))
    %                       for P model-input variables, A components,
    %                       A0 = MeanCentered
    %       TrainSSE      - calibration sum of squared residuals
    %       A0, MeanCentered, NumComponents, NumSamples, Estimator
    %
    %   Methods: predict (1 / -1 labels), predictResiduals and scoreSamples
    %   (DModX values), fitPredict, fitPredictResiduals.
    %
    %   Notes:
    %       P is the number of variables the model sees (after a pipeline
    %       prefix such as RangeSelector), where the residual lives; up to
    %       0.18 it was the raw width passed to fit, which gave a wrong limit
    %       when the prefix kept fewer variables. Guide: docs/DIAGNOSTICS.md.
    %       Limit is the same as CriticalValue.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       model = fit(patworks.decomposition.PCA(NumComponents=3), cal);
    %       detector = fit(patworks.outliers.DModX(model), cal);
    %       distance = predictResiduals(detector, d.role("test"));
    %       disp([max(distance) detector.CriticalValue])
    %
    %   See also patworks.outliers.QResiduals, patworks.outliers.HotellingT2,
    %   patworks.plot.outlierMap

    properties (SetAccess = private)
        MeanCentered = true
        TrainSSE = []
        A0 = []
    end

    methods
        function obj = DModX(model, options)
            arguments
                model
                options.Confidence (1,1) {mustBeNumeric,mustBeReal,mustBeFinite, ...
                    mustBeGreaterThan(options.Confidence,0), ...
                    mustBeLessThan(options.Confidence,1)} = 0.95
                options.MeanCentered (1,1) ...
                    {mustBeA(options.MeanCentered,'logical')} = true
            end
            obj@patworks.outliers.internal.ModelResiduals(model,options.Confidence);
            obj.MeanCentered = options.MeanCentered;
        end
    end

    methods (Access = protected)
        function obj = fitResidualsCore(obj, X, ~)
            residual = patworks.outliers.internal.residualSpectrum(X,obj.Estimator);
            obj.TrainSSE = sum(residual.^2,'all');
            obj.A0 = double(obj.MeanCentered);
            variableDegrees = obj.NumModelFeatures-obj.NumComponents;
            sampleDegrees = obj.NumSamples-obj.NumComponents-obj.A0;
            obj.CriticalValue = sqrt(patworks.outliers.internal.fQuantile( ...
                obj.Confidence,variableDegrees,sampleDegrees*variableDegrees));
        end

        function values = computeResidualsCore(obj, X, ~)
            residual = patworks.outliers.internal.residualSpectrum(X,obj.Estimator);
            variableDegrees = obj.NumModelFeatures-obj.NumComponents;
            sampleDegrees = obj.NumSamples-obj.NumComponents-obj.A0;
            sampleVariance = sum(residual.^2,2)/variableDegrees;
            modelVariance = obj.TrainSSE/(sampleDegrees*variableDegrees);
            values = patworks.outliers.internal.realSqrt(sampleVariance/modelVariance);
        end
    end
end
