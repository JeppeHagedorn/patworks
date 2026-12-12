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
    %                    CalibrationLimit (an error,
    %                    patworks:outliers:NoCalibrationLimit, when that
    %                    limit is undefined)
    %
    %   Properties (after fit):
    %       PredictionLimit  - limit for a new sample, independent of the
    %                          calibration: A*(N^2-1)/(N*(N-A)) *
    %                          F^-1(Confidence; A, N-A) (Tracy, Young &
    %                          Mason 1992; Jackson 1991; Nomikos &
    %                          MacGregor 1995)
    %       CalibrationLimit - limit for a calibration sample (one of the
    %                          N that set the scores): (N-1)^2/N *
    %                          Beta^-1(Confidence; A/2, (N-A-1)/2) (Tracy,
    %                          Young & Mason 1992); NaN when N-A-1 < 1
    %       CriticalValue    - the limit predict uses by default: the same as
    %                          PredictionLimit (Limit is the same too)
    %       NumInformativeComponents - A in the limits: the components T²
    %                          sums over, i.e. NumComponents without the
    %                          null ones of a rank-deficient model (see Notes)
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
    %       matrix, also on an N-1 divisor. The two limits are exact for
    %       T² of A fixed variables (a fixed rotation, e.g. A = P) under
    %       multivariate normality (Tracy, Young & Mason 1992): then about
    %       1 - Confidence of the calibration rows exceed CalibrationLimit
    %       and of new rows exceed PredictionLimit. For latent scores fitted
    %       on the same data (PCA or PLS with A < P, whose directions are
    %       chosen from the calibration rows, and for PLS also from y) they
    %       are the standard approximation, not exact: the leading score
    %       variances are biased upward, so the false-alarm rate of new
    %       rows can differ from 1 - Confidence.
    %       A is the number of informative components: components whose
    %       calibration score variance is below 1e-12 times the largest
    %       (PLS components past MaxStableComponents, PCA components above
    %       the rank of the centred data, e.g. the last of N components
    %       when N <= P) are null, add nothing to T², and are not counted,
    %       as in sampleDiagnostics. CalibrationLimit is NaN when N-A-1 < 1,
    %       PredictionLimit when N-A < 1.
    %       The limits depend only on A and N (the model's calibration rows,
    %       not the rows of XCAL); fit does not change the model.
    %       The same model and data give the same T², limits and flags in
    %       patworks.diagnostics.sampleDiagnostics, OutlierTriagePlot,
    %       summarizeWorkflow, the Diagnostics window, PLSInspector and
    %       PCAInspector (calibration rows against CalibrationLimit, other
    %       rows against PredictionLimit); patworks.plot.outlierMap and
    %       patworks.plot.distances draw PredictionLimit for every row.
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
        PredictionLimit = NaN % T² limit for a new sample (Tracy, Young & Mason F form)
        CalibrationLimit = NaN % T² limit for a calibration sample (Beta form)
        NumInformativeComponents = 0 % Components T² sums over (non-null score variance)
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
            limit = obj.PredictionLimit;
            if options.Cohort == "calibration"
                limit = obj.CalibrationLimit;
                if obj.IsFitted && ~isfinite(limit)
                    error('patworks:outliers:NoCalibrationLimit', ...
                        ['CalibrationLimit is undefined for %d calibration rows and %d ' ...
                        'components (it needs N-A-1 >= 1): use fewer components or ' ...
                        'compare with PredictionLimit (Cohort="new").'], ...
                        obj.NumSamples, obj.NumInformativeComponents);
                end
            end
            values = obj.predictResiduals(X, y, Metadata=options.Metadata);
            labels = ones(size(values));
            labels(values > limit) = -1;
        end
    end

    methods (Access = protected)
        function obj = fitResidualsCore(obj, ~, ~)
            % Limits for T² on N-1 score variances (Tracy, Young & Mason
            % 1992); computeResidualsCore uses that divisor. A is the
            % number of components T² actually sums over: a rank-deficient
            % model (PLS past MaxStableComponents, PCA with more components
            % than the centred rank) has null scores that add nothing to
            % T², so its limits are those of the informative components,
            % as in sampleDiagnostics (outlierTriage).
            [~, informative] = obj.scoreVariances();
            obj.NumInformativeComponents = nnz(informative);
            obj.CalibrationLimit = NaN;
            obj.PredictionLimit = NaN;
            if obj.NumInformativeComponents > 0
                [obj.CalibrationLimit, obj.PredictionLimit] = ...
                    patworks.diagnostics.internal.hotellingLimits( ...
                    obj.NumSamples, obj.NumInformativeComponents, obj.Confidence);
            end
            obj.CriticalValue = obj.PredictionLimit;
        end

        function [variances, informative] = scoreVariances(obj)
            % Calibration score variances on an N-1 divisor and the mask of
            % components that are not numerically null (a count above the
            % rank of the centred data: their variance is rounding noise).
            % Models with correlated scores (ScoreWhitening) use all their
            % components.
            estimator = obj.Estimator;
            if isprop(estimator, 'ScoreWhitening') && ~isempty(estimator.ScoreWhitening)
                variances = [];
                informative = true(1, size(estimator.ScoreWhitening, 2));
                return
            end
            if patworks.outliers.internal.modelKind(estimator) == "pca"
                variances = estimator.ExplainedVariance(:).';
            else
                variances = var(estimator.XScores, 0, 1);   % N-1 divisor, as PCA
            end
            scale = sqrt(variances);
            informative = scale > 1e-12 * max([scale, 0]);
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
            [variances, informative] = obj.scoreVariances();
            values = sum(scores(:, informative).^2 ./ variances(informative), 2);
        end
    end
end
