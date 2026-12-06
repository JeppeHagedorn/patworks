classdef HotellingT2 < patworks.outliers.internal.ModelResiduals
    %HotellingT2 - Flag samples far from the calibration centre inside a PCA or PLS model
    %   OBJ = patworks.outliers.HotellingT2(MODEL) wraps a fitted model;
    %   FITTED = fit(OBJ,XCAL) sets the T² limit and predict(FITTED,X) returns
    %   1 (inside) or -1 (above the limit) for each sample of X. T² is the sum
    %   of squared scores, each divided by its calibration variance: a large T²
    %   means the sample is extreme but inside the model (an extrapolation).
    %   Use it to screen new samples before trusting a prediction; use
    %   QResiduals for samples the model does not describe and
    %   patworks.plot.outlierMap to see both at once.
    %
    %   Inputs:
    %       MODEL - fitted PCA, RotatedPCA, SparsePCA, PLS, RotatedPredictor,
    %               or a fitted Pipeline ending in one; it is not refitted
    %       XCAL  - calibration spectra (matrix or SpectralData) in the raw
    %               units the model was fitted on; a pipeline prefix is applied
    %
    %   Options:
    %       Confidence - confidence level of the limit, in (0,1) (0.95)
    %
    %   Properties (after fit):
    %       CriticalValue - the T² limit, A*(N-1)/(N-A)*F(Confidence; A, N-A)
    %                       for A components and N calibration samples
    %       NumComponents, NumSamples, Estimator, Preprocessing, IsFitted
    %
    %   Methods: predict (1 / -1 labels), predictResiduals and scoreSamples
    %   (T² values), fitPredict, fitPredictResiduals. All take SpectralData or
    %   a matrix; Metadata=M passes pipeline metadata.
    %
    %   Notes:
    %       The limit depends only on A and N; fit does not change the model.
    %       PCA divides by score variances with an N-1 divisor, PLS by the
    %       calibration score variances with an N divisor; models with
    %       correlated scores (ScoreWhitening) use their whitening matrix.
    %       Guide: docs/DIAGNOSTICS.md.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       model = fit(patworks.decomposition.PCA(NumComponents=3), cal);
    %       detector = fit(patworks.outliers.HotellingT2(model), cal);
    %       flags = predict(detector, d.role("test"));
    %       t2 = predictResiduals(detector, d.role("test"));
    %       fprintf("%d of %d test samples above the T2 limit %.2f\n", sum(flags == -1), numel(flags), detector.CriticalValue);
    %
    %   See also patworks.outliers.QResiduals, patworks.outliers.DModX,
    %   patworks.plot.outlierMap, patworks.plot.distances

    methods
        function obj = HotellingT2(model, options)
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
        function obj = fitResidualsCore(obj, ~, ~)
            dofResidual = obj.NumSamples - obj.NumComponents;
            quantile = patworks.outliers.internal.fQuantile( ...
                obj.Confidence, obj.NumComponents, dofResidual);
            obj.CriticalValue = quantile * obj.NumComponents * ...
                (obj.NumSamples - 1) / dofResidual;
        end

        function values = computeResidualsCore(obj, X, ~)
            estimator = obj.Estimator;
            if ismethod(estimator, 'transformLatent')
                scores = estimator.transformLatent(X);
            else
                scores = estimator.transform(X);
            end
            if isprop(estimator, 'ScoreWhitening') && ~isempty(estimator.ScoreWhitening)
                whitened = (scores - estimator.ScoreMean) * estimator.ScoreWhitening;
                values = sum(whitened.^2, 2);
                return
            end
            if patworks.outliers.internal.modelKind(estimator) == "pca"
                variances = estimator.ExplainedVariance(:).';
            else
                variances = var(estimator.XScores, 1, 1);
            end
            values = sum(scores.^2 ./ variances, 2);
        end
    end
end
