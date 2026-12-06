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
    %       CriticalValue    - the conventional limit A*(N-1)/(N-A)*F(Confidence;
    %                          A, N-A), used by predict (unchanged for
    %                          compatibility with reference implementations)
    %       PredictionLimit  - exact limit for a new sample, independent of the
    %                          calibration: A*(N^2-1)/(N*(N-A))*F(Confidence;
    %                          A, N-A) (Jackson 1991; Nomikos & MacGregor 1995)
    %       CalibrationLimit - exact limit for a calibration sample (one of the
    %                          N that set the scores): (N-1)^2/N *
    %                          Beta(Confidence; A/2, (N-A-1)/2) (Tracy, Young &
    %                          Mason 1992)
    %       NumComponents, NumSamples, Estimator, Preprocessing, IsFitted
    %
    %   Methods: predict (1 / -1 labels), predictResiduals and scoreSamples
    %   (T² values), fitPredict, fitPredictResiduals. All take SpectralData or
    %   a matrix; Metadata=M passes pipeline metadata.
    %
    %   Notes:
    %       The limits depend only on A and N; fit does not change the model.
    %       PCA divides by score variances with an N-1 divisor, PLS by the
    %       calibration score variances with an N divisor; models with
    %       correlated scores (ScoreWhitening) use their whitening matrix.
    %       PredictionLimit and CalibrationLimit are scaled by the same
    %       divisor (N/(N-1) for PLS), so about 1 - Confidence of the samples
    %       from the calibration population exceed them; CriticalValue is
    %       not scaled.
    %       Guide: docs/DIAGNOSTICS.md.
    %       Limit is the same as CriticalValue.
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

    properties (SetAccess = protected)
        PredictionLimit = NaN % Exact T² limit for a new sample
        CalibrationLimit = NaN % Exact T² limit for a calibration sample
    end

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
            n = obj.NumSamples;
            A = obj.NumComponents;
            scale = obj.divisorScale();
            obj.PredictionLimit = scale * quantile * A * (n^2 - 1) / (n * dofResidual);
            obj.CalibrationLimit = NaN;
            if n - A - 1 > 0
                obj.CalibrationLimit = scale * (n - 1)^2 / n * ...
                    betaincinv(obj.Confidence, A / 2, (n - A - 1) / 2);
            end
        end

        function scale = divisorScale(obj)
            % T² here = scale * T² with N-1 score variances (the limits' convention).
            estimator = obj.Estimator;
            n = obj.NumSamples;
            if isprop(estimator, 'ScoreWhitening') && ~isempty(estimator.ScoreWhitening)
                used = diag(estimator.ScoreCovariance).';
                scale = mean(var(double(estimator.XScores), 0, 1) ./ used);
            elseif patworks.outliers.internal.modelKind(estimator) == "pca"
                scale = 1;
            else
                scale = n / (n - 1);   % var(XScores, 1): N divisor
            end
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
            % Skip numerically null components (a count above the rank of
            % the centred data): their variance is rounding noise.
            scale = sqrt(variances);
            informative = scale > 1e-12 * max([scale, 0]);
            values = sum(scores(:, informative).^2 ./ variances(informative), 2);
        end
    end
end
