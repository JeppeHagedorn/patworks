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
    %                       A0 = MeanCentered, N = CalibrationRows
    %       TrainSSE      - calibration sum of squared residuals
    %       CalibrationRows - rows of XCAL (N above): the pooled SD is
    %                       sqrt(TrainSSE/((N-A-A0)*(P-A)))
    %       A0, MeanCentered, NumComponents, NumSamples, Estimator
    %
    %   Methods: predict (1 / -1 labels), predictResiduals and scoreSamples
    %   (DModX values), fitPredict, fitPredictResiduals.
    %   predictResiduals(FITTED,X,Workset=true) and predict(...,Workset=true)
    %   treat the rows of X as calibration (workset) rows: their values are
    %   multiplied by sqrt(N/(N-A-A0)), the SIMCA correction for a residual
    %   that the model fit has shrunk, so a typical calibration sample has
    %   DModX about 1. fitPredict and fitPredictResiduals always do this,
    %   because the rows they score are the rows of XCAL. The default
    %   (Workset=false) is for new samples.
    %
    %   Notes:
    %       P is the number of variables the model sees (after a pipeline
    %       prefix such as RangeSelector), where the residual lives; up to
    %       0.18 it was the raw width passed to fit, which gave a wrong limit
    %       when the prefix kept fewer variables. N is the number of rows
    %       of XCAL, the spectra whose residuals make TrainSSE; up to 0.20
    %       it was the model's calibration count NumSamples, so an XCAL with
    %       more or fewer rows than the model's calibration set gave a
    %       pooled SD too large or too small. Up to 0.20 calibration rows
    %       had no workset correction, so their DModX was about
    %       sqrt((N-A-A0)/N) (0.89 for N = 20, A = 3). The correction
    %       assumes XCAL is the set the model was fitted on (Eriksson et al.,
    %       Multi- and Megavariate Data Analysis, Umetrics 2006). Rows are
    %       not recognised by content: pass Workset=true for them.
    %       Guide: docs/DIAGNOSTICS.md.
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
        CalibrationRows = []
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

    methods
        function values = predictResiduals(obj, X, y, options)
            %predictResiduals - DModX values without changing the fit
            %   V = predictResiduals(OBJ,X) scores new samples;
            %   V = predictResiduals(OBJ,X,Workset=true) scores calibration
            %   rows with the SIMCA correction sqrt(N/(N-A-A0)). Validate
            %   (check the width, true) and Metadata (for the pipeline
            %   prefix) are as in the other detectors.
            arguments
                obj (1,1) patworks.outliers.DModX
                X
                y = []
                options.Validate (1,1) {mustBeA(options.Validate, 'logical')} = true
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
                options.Workset (1,1) {mustBeA(options.Workset, 'logical')} = false
            end
            values = predictResiduals@patworks.outliers.internal.ModelResiduals( ...
                obj, X, y, Validate=options.Validate, Metadata=options.Metadata);
            if options.Workset
                values = values*obj.worksetFactor();
            end
        end

        function labels = predict(obj, X, y, options)
            %PREDICT - Return -1 above the limit and 1 otherwise
            %   LABELS = predict(OBJ,X,Workset=true) labels calibration rows
            %   with the workset correction (see predictResiduals).
            arguments
                obj (1,1) patworks.outliers.DModX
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
            %fitPredictResiduals - Fit on XCAL and return its workset DModX
            arguments
                obj (1,1) patworks.outliers.DModX
                X
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
            end
            obj = obj.fit(X, y, Metadata=options.Metadata);
            values = obj.predictResiduals(X, y, Metadata=options.Metadata, Workset=true);
        end

        function [labels, obj] = fitPredict(obj, X, y, options)
            %fitPredict - Fit on XCAL and label its rows as the workset
            arguments
                obj (1,1) patworks.outliers.DModX
                X
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
            end
            obj = obj.fit(X, y, Metadata=options.Metadata);
            labels = obj.predict(X, y, Metadata=options.Metadata, Workset=true);
        end
    end

    methods (Access = protected)
        function factor = worksetFactor(obj)
            % SIMCA correction for rows the model was fitted on:
            % sqrt(N/(N-A-A0)), N the calibration rows.
            obj.requireFitted();
            rows = obj.CalibrationRows;
            if isempty(rows)
                rows = obj.NumSamples;
            end
            degrees = obj.sampleDegrees();
            if degrees > 0
                factor = sqrt(rows/degrees);
            else
                factor = NaN;
            end
        end

        function obj = fitResidualsCore(obj, X, ~)
            residual = patworks.outliers.internal.residualSpectrum(X,obj.Estimator);
            obj.TrainSSE = sum(residual.^2,'all');
            obj.A0 = double(obj.MeanCentered);
            obj.CalibrationRows = size(residual,1);
            variableDegrees = obj.NumModelFeatures-obj.NumComponents;
            sampleDegrees = obj.sampleDegrees();
            obj.CriticalValue = sqrt(patworks.outliers.internal.fQuantile( ...
                obj.Confidence,variableDegrees,sampleDegrees*variableDegrees));
        end

        function values = computeResidualsCore(obj, X, ~)
            residual = patworks.outliers.internal.residualSpectrum(X,obj.Estimator);
            variableDegrees = obj.NumModelFeatures-obj.NumComponents;
            sampleDegrees = obj.sampleDegrees();
            sampleVariance = sum(residual.^2,2)/variableDegrees;
            modelVariance = obj.TrainSSE/(sampleDegrees*variableDegrees);
            values = patworks.outliers.internal.realSqrt(sampleVariance/modelVariance);
        end

        function degrees = sampleDegrees(obj)
            % Degrees of freedom of TrainSSE over the samples: the rows that
            % gave it (a detector saved before 0.21 has no CalibrationRows).
            rows = obj.CalibrationRows;
            if isempty(rows)
                rows = obj.NumSamples;
            end
            degrees = rows-obj.NumComponents-obj.A0;
        end
    end
end
