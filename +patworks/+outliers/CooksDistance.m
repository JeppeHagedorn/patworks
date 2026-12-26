classdef CooksDistance
    %CooksDistance - Flag calibration samples that pull the regression (Cook's distance)
    %   OBJ = patworks.outliers.CooksDistance(MODEL) wraps a fitted regression;
    %   FITTED = fit(OBJ,XCAL,YCAL) computes Cook's distance for every
    %   calibration sample, and predict(FITTED,XCAL,YCAL) returns -1 above the
    %   line, 1 below and NaN where it is undefined. Cook's distance combines a
    %   sample's residual and leverage: how much the fitted predictions move
    %   when the sample is left out. Use it to find influential calibration
    %   samples before you trust a model; use QResiduals or HotellingT2 to
    %   screen new samples (Cook's distance exists for the calibration set only).
    %
    %   Inputs:
    %       MODEL      - fitted MLR, PCR, continuous PLS, or a fitted Pipeline
    %                    ending in one (deterministic, row-preserving prefix)
    %       XCAL, YCAL - the original calibration spectra and responses, in
    %                    their original order, or SpectralData holding both
    %
    %   Options:
    %       Method     - "conditional" (default): classical formula with the
    %                    fitted LVs and preprocessing fixed (exact for MLR);
    %                    "refit": refit without each sample and compare
    %                    predictions over the calibration rows
    %       Threshold  - screening line ([] = 4/N for N calibration samples)
    %       Components - LV counts to evaluate ([] = the fitted count only;
    %                    a vector keeps one result page per count)
    %       NJobs      - parallel workers for Method="refit" ("auto"; 1 = serial)
    %   Options of fit:
    %       Metadata       - pipeline metadata passed to the prefix (struct())
    %       SampleMetadata - row-aligned metadata, one row per calibration
    %                        sample, removed with the sample in "refit" (struct());
    %                        the SampleIDs of a SpectralData are added to it
    %
    %   Properties (after fit):
    %       CriticalValue   - the line used by predict (4/N or Threshold)
    %       Statistics      - struct from patworks.diagnostics.regressionInfluence:
    %                         CooksDistance (N-by-responses[-by-counts]),
    %                         Leverage, Residuals, Predictions, Defined, ...
    %       ComponentCounts, Definition, NumSamples, NumFeaturesIn, IsFitted
    %
    %   Methods: predict (-1 / 1 / NaN labels), predictResiduals and
    %   scoreSamples (Cook's distances), fitPredict, fitPredictResiduals. They
    %   accept only the calibration data passed to fit; other data is an error.
    %
    %   Notes:
    %       4/N is a screening heuristic, not a confidence limit or a removal
    %       rule. Zero residual variance, unit leverage or too few residual
    %       degrees of freedom give NaN. Guide: docs/DIAGNOSTICS.md.
    %       Limit is the same as CriticalValue.
    %
    %   References:
    %       Cook, R.D. (1977). Detection of influential observation in linear
    %         regression. Technometrics 19, 15-18.
    %       For PCR and PLS Method="conditional" treats the scores as fixed
    %       regressors, an approximation; Method="refit" recomputes the
    %       deleted-case fits instead of using the formula.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       model = fit(patworks.regression.PLS(NumComponents=4), cal);
    %       detector = fit(patworks.outliers.CooksDistance(model), cal);
    %       flags = predict(detector, cal);
    %       fprintf("%d of %d calibration samples above 4/N\n", sum(flags == -1), numel(flags));
    %
    %   See also patworks.diagnostics.regressionInfluence, patworks.plot.distances,
    %   patworks.outliers.StudentizedResiduals, patworks.outliers.Leverage

    properties (SetAccess = private)
        Model
        Components = []
        Threshold = []
        Method = "conditional"
        NJobs = "auto"
        IsFitted = false
        NumFeaturesIn = 0
        NumSamples = 0
        ComponentCounts = []
        CriticalValue = NaN
        Definition = ""
        Statistics = struct()
    end

    properties (Access = private)
        CalibrationX = []
        CalibrationY = []
        CalibrationMetadata = struct()
        CalibrationSampleMetadata = struct()
    end

    methods
        function obj = CooksDistance(model, options)
            arguments
                model
                options.Components {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = []
                options.Threshold {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonnegative} = []
                options.Method {mustBeTextScalar, mustBeMember(options.Method, ["conditional", "refit"])} = "conditional"
                options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
            end
            if ~isempty(options.Threshold) && ~isscalar(options.Threshold)
                error('patworks:outliers:InfluenceThreshold', ...
                    'Threshold must be empty or a nonnegative scalar.');
            end
            obj.Model = model;
            obj.Components = options.Components;
            obj.Threshold = options.Threshold;
            obj.Method = string(options.Method);
            obj.NJobs = options.NJobs;
        end

        function obj = fit(obj, X, Y, options)
            %FIT - Retain verified calibration-case influence statistics
            arguments
                obj
                X
                Y = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
                options.SampleMetadata (1,1) {mustBeA(options.SampleMetadata, 'struct')} = struct()
            end
            callerHadIDs = isfield(options.Metadata, 'SampleIDs');
            [X, Y, options.Metadata] = patworks.internal.unwrapData(X, Y, options.Metadata);
            X = patworks.internal.matrix(X);
            % SampleIDs adopted from a SpectralData are one per row, so a
            % deleted fit must slice them: they go with SampleMetadata (a
            % SampleIDs field given there wins). Only these local copies
            % change; the cohort check of predictResiduals compares the
            % metadata as unwrapData returned it.
            staticMetadata = options.Metadata;
            rowMetadata = options.SampleMetadata;
            if ~callerHadIDs && isfield(staticMetadata, 'SampleIDs')
                if ~isfield(rowMetadata, 'SampleIDs')
                    rowMetadata.SampleIDs = staticMetadata.SampleIDs;
                end
                staticMetadata = rmfield(staticMetadata, 'SampleIDs');
            end
            data = patworks.diagnostics.regressionInfluence( ...
                obj.Model, X, Y, Components=obj.Components, ...
                Metadata=staticMetadata, SampleMetadata=rowMetadata, ...
                Method=obj.Method, NJobs=obj.NJobs);
            if isempty(obj.Components)
                data = finalPath(data);
            end

            obj.Statistics = data;
            obj.ComponentCounts = data.ComponentCounts;
            obj.Definition = data.Definition;
            if isempty(obj.Threshold)
                obj.CriticalValue = data.Threshold;
            else
                obj.CriticalValue = obj.Threshold;
                obj.Statistics.ThresholdMethod = "explicit user screening threshold";
            end
            obj.Statistics.Threshold = obj.CriticalValue;

            obj.CalibrationX = X;
            obj.CalibrationY = patworks.regression.internal.responseMatrix(Y, size(X, 1), []);
            obj.CalibrationMetadata = options.Metadata;
            obj.CalibrationSampleMetadata = options.SampleMetadata;
            obj.NumFeaturesIn = size(X, 2);
            obj.NumSamples = size(X, 1);
            obj.IsFitted = true;
        end

        function values = predictResiduals(obj, X, Y, options)
            %predictResiduals - Return statistics for the same calibration data
            arguments
                obj
                X
                Y = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = obj.CalibrationMetadata
                options.SampleMetadata (1,1) {mustBeA(options.SampleMetadata, 'struct')} = obj.CalibrationSampleMetadata
            end
            [X, Y, options.Metadata] = patworks.internal.unwrapData(X, Y, options.Metadata);
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted', 'Fit the Cook detector first.');
            end
            if isempty(Y)
                error('patworks:outliers:MissingResponses', ...
                    'Calibration responses are required.');
            end
            X = patworks.internal.matrix(X);
            Y = patworks.regression.internal.responseMatrix(Y, size(X, 1), []);
            sameCohort = isequal(X, obj.CalibrationX) && ...
                isequal(Y, obj.CalibrationY) && ...
                isequaln(options.Metadata, obj.CalibrationMetadata) && ...
                isequaln(options.SampleMetadata, obj.CalibrationSampleMetadata);
            if ~sameCohort
                error('patworks:outliers:InfluenceCalibrationOnly', ...
                    'Cook statistics are defined here only for the retained original calibration cohort, responses and metadata.');
            end
            values = obj.Statistics.CooksDistance;
        end

        function values = scoreSamples(obj, X, Y, options)
            %scoreSamples - Return calibration Cook distances with responses
            arguments
                obj
                X
                Y = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = obj.CalibrationMetadata
                options.SampleMetadata (1,1) {mustBeA(options.SampleMetadata, 'struct')} = obj.CalibrationSampleMetadata
            end
            values = obj.predictResiduals( ...
                X, Y, Metadata=options.Metadata, SampleMetadata=options.SampleMetadata);
        end

        function labels = predict(obj, X, Y, options)
            %PREDICT - Flag large calibration influence without hiding NaN
            arguments
                obj
                X
                Y = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = obj.CalibrationMetadata
                options.SampleMetadata (1,1) {mustBeA(options.SampleMetadata, 'struct')} = obj.CalibrationSampleMetadata
            end
            values = obj.predictResiduals( ...
                X, Y, Metadata=options.Metadata, SampleMetadata=options.SampleMetadata);
            labels = ones(size(values));
            labels(values > obj.CriticalValue) = -1;
            labels(isnan(values)) = NaN;
        end

        function [values, obj] = fitPredictResiduals(obj, X, Y, options)
            %fitPredictResiduals - Fit and return calibration influence values
            arguments
                obj
                X
                Y = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
                options.SampleMetadata (1,1) {mustBeA(options.SampleMetadata, 'struct')} = struct()
            end
            obj = obj.fit( ...
                X, Y, Metadata=options.Metadata, SampleMetadata=options.SampleMetadata);
            values = obj.Statistics.CooksDistance;
        end

        function [labels, obj] = fitPredict(obj, X, Y, options)
            %fitPredict - Fit and return calibration screening labels
            arguments
                obj
                X
                Y = []
                options.Metadata (1,1) {mustBeA(options.Metadata, 'struct')} = struct()
                options.SampleMetadata (1,1) {mustBeA(options.SampleMetadata, 'struct')} = struct()
            end
            obj = obj.fit( ...
                X, Y, Metadata=options.Metadata, SampleMetadata=options.SampleMetadata);
            labels = obj.predict(X, Y);
        end
    end

    properties (Dependent)
        Limit
    end

    methods
        function value = get.Limit(obj)
            value = obj.CriticalValue;
        end
    end
end

function data = finalPath(data)
    tensorFields = [ ...
        "CooksDistance", "Residuals", "Predictions", "ModelPredictions", ...
        "ErrorVariance", "LogErrorVariance", "ResidualScale", ...
        "ScaledResidualEnergy", "PerfectFit", "Defined", "PredictionAgreement"];
    for field = tensorFields
        data.(field) = data.(field)(:, :, end);
    end

    matrixFields = ["Leverage", "HighLeverage", "RefitStatus"];
    for field = matrixFields
        data.(field) = data.(field)(:, end);
    end

    optionalFields = ["RefitErrorIdentifier", "RefitMessage"];
    for field = optionalFields
        if isfield(data, field)
            data.(field) = data.(field)(:, end);
        end
    end

    vectorFields = [ ...
        "ComponentCounts", "DesignRank", "ResidualDF", ...
        "ResidualDFValid", "ValidComponents"];
    for field = vectorFields
        data.(field) = data.(field)(end);
    end
end
