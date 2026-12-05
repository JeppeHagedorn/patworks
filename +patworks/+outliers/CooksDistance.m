classdef CooksDistance
    %CooksDistance - Screen calibration-case regression influence
    %   OBJ = CooksDistance(MODEL, Components=A, Threshold=T, Method=M)
    %   wraps a fitted native MLR, PCR, continuous PLS, or Pipeline and
    %   retains calibration influence statistics (default Method="conditional",
    %   or "refit" for deleted-case refits; default Threshold=4/N).
    %
    %   predictResiduals and scoreSamples return Cook's D only for the
    %   original calibration cohort and responses; predict returns -1 above
    %   CriticalValue, 1 otherwise, and NaN where influence is undefined.
    %
    %   See also patworks.inspector.regressionInfluence, Leverage,
    %       StudentizedResiduals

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
            [X, Y, options.Metadata] = patworks.internal.unwrapData(X, Y, options.Metadata);
            X = patworks.internal.matrix(X);
            data = patworks.inspector.regressionInfluence( ...
                obj.Model, X, Y, Components=obj.Components, ...
                Metadata=options.Metadata, SampleMetadata=options.SampleMetadata, ...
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
                error('patworks:NotFitted', 'Fit the Cook detector first.');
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
                error('patworks:inspector:InfluenceCalibrationOnly', ...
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
