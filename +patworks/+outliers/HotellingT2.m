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
    %       Confidence - confidence level of the limits, in (0,1) (0.95)
    %   Options of predict:
    %       Cohort     - "new" (default): rows not used to fit the model,
    %                    compared with PredictionLimit; "calibration": the N
    %                    rows the model was fitted on, compared with
    %                    CalibrationLimit
    %
    %   Properties (after fit):
    %       PredictionLimit  - exact limit for a new sample, independent of the
    %                          calibration: A*(N^2-1)/(N*(N-A))*F(Confidence;
    %                          A, N-A) (Tracy, Young & Mason 1992; Jackson
    %                          1991; Nomikos & MacGregor 1995)
    %       CalibrationLimit - exact limit for a calibration sample (one of the
    %                          N that set the scores): (N-1)^2/N *
    %                          Beta(Confidence; A/2, (N-A-1)/2) (Tracy, Young &
    %                          Mason 1992); NaN when N-A-1 < 1
    %       CriticalValue    - the limit predict uses by default: the same as
    %                          PredictionLimit (Limit is the same too)
    %       NumComponents, NumSamples, Estimator, Preprocessing, IsFitted
    %
    %   Methods: predict (1 / -1 labels), predictResiduals and scoreSamples
    %   (T² values), fitPredict, fitPredictResiduals. All take SpectralData or
    %   a matrix; Metadata=M passes pipeline metadata. fitPredict compares
    %   with PredictionLimit; for the model's own calibration rows call
    %   predict(FITTED, XCAL, Cohort="calibration").
    %
    %   Notes:
    %       T² = sum over components of t_a^2 / var(t_a), the score variances
    %       of the N calibration rows on an N-1 divisor, for every model (PCA
    %       sample eigenvalues, PLS and PLS-DA calibration scores); models
    %       with correlated scores (ScoreWhitening) use their whitening
    %       matrix, also on an N-1 divisor. Under multivariate normality
    %       about 1 - Confidence of the calibration rows exceed
    %       CalibrationLimit and of new rows exceed PredictionLimit.
    %       The limits depend only on A and N (the model's calibration rows,
    %       not the rows of XCAL); fit does not change the model.
    %       The same model and data give the same T², limits and flags in
    %       patworks.diagnostics.sampleDiagnostics, OutlierTriagePlot,
    %       summarizeWorkflow, the Diagnostics window, PLSInspector and
    %       PCAInspector (calibration rows against CalibrationLimit, other
    %       rows against PredictionLimit); patworks.plot.outlierMap and
    %       patworks.plot.distances draw PredictionLimit for every row.
    %       Until 0.20 PLS T² used an N
    %       divisor and CriticalValue was A*(N-1)/(N-A)*F(Confidence; A, N-A).
    %       Guide: docs/DIAGNOSTICS.md (which tool uses which T² limit).
    %
    %   References:
    %       Tracy ND, Young JC, Mason RL (1992). Multivariate control charts
    %       for individual observations. J. Quality Technology 24(2):88-95.
    %       Jackson JE (1991). A User's Guide to Principal Components. Wiley.
    %       Nomikos P, MacGregor JF (1995). Multivariate SPC charts for
    %       monitoring batch processes. Technometrics 37(1):41-59.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       model = fit(patworks.decomposition.PCA(NumComponents=3), cal);
    %       detector = fit(patworks.outliers.HotellingT2(model), cal);
    %       flags = predict(detector, d.role("test"));
    %       calFlags = predict(detector, cal, Cohort="calibration");
    %       fprintf("%d of %d test samples above the T2 limit %.2f\n", sum(flags == -1), numel(flags), detector.PredictionLimit);
    %       fprintf("%d of %d calibration samples above %.2f\n", sum(calFlags == -1), numel(calFlags), detector.CalibrationLimit);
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

    methods
        function labels = predict(obj, X, y, options)
            %PREDICT - Return -1 above the T² limit of the rows' cohort and 1 otherwise
            %   LABELS = predict(FITTED,X) compares with PredictionLimit;
            %   predict(FITTED,XCAL,Cohort="calibration") with CalibrationLimit.
            arguments
                obj (1,1) patworks.outliers.HotellingT2
                X
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
                options.Cohort {mustBeTextScalar, mustBeMember(options.Cohort, ["new", "calibration"])} = "new"
            end
            values = obj.predictResiduals(X, y, Metadata=options.Metadata);
            limit = obj.PredictionLimit;
            if options.Cohort == "calibration"
                limit = obj.CalibrationLimit;
            end
            labels = ones(size(values));
            labels(values > limit) = -1;
        end
    end

    methods (Access = protected)
        function obj = fitResidualsCore(obj, ~, ~)
            % Exact limits for T² on N-1 score variances (Tracy, Young &
            % Mason 1992); computeResidualsCore uses that divisor.
            [obj.CalibrationLimit, obj.PredictionLimit] = ...
                patworks.diagnostics.internal.hotellingLimits( ...
                obj.NumSamples, obj.NumComponents, obj.Confidence);
            obj.CriticalValue = obj.PredictionLimit;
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
                variances = var(estimator.XScores, 0, 1);   % N-1 divisor, as PCA
            end
            % Skip numerically null components (a count above the rank of
            % the centred data): their variance is rounding noise.
            scale = sqrt(variances);
            informative = scale > 1e-12 * max([scale, 0]);
            values = sum(scores(:, informative).^2 ./ variances(informative), 2);
        end
    end
end
