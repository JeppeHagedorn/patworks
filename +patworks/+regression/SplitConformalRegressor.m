classdef SplitConformalRegressor
    %SplitConformalRegressor - Prediction intervals with guaranteed coverage (split conformal)
    %   OBJ = patworks.regression.SplitConformalRegressor(ESTIMATOR) wraps an
    %   unfitted regressor or Pipeline. FITTED = fit(OBJ,X,Y) holds out a
    %   random CalibrationFraction of the rows, fits ESTIMATOR on the rest and
    %   stores the absolute residuals of the held-out rows; [LO,HI,P] =
    %   predictInterval(FITTED,XNEW) returns intervals that contain the true
    %   value with probability Coverage for new samples from the same
    %   population. Use it when you need an honest interval without
    %   distributional assumptions; use patworks.modelSelection.bootstrapPLS
    %   for PLS-specific intervals that also use all samples to fit.
    %
    %   Options:
    %       Coverage            - target coverage of the intervals (0.95)
    %       Method              - "marginal" (default; one interval per
    %                             response) or "joint" (all responses covered
    %                             together, widths scaled by response SD)
    %       CalibrationFraction - share of rows held out to calibrate (0.25)
    %       Seed                - seed of the hold-out split (2300)
    %       GroupField          - metadata field whose groups (batches,
    %                             replicates) stay on one side of the split ("")
    %       SampleMetadataFields - Metadata fields with one row per sample
    %   fit(OBJ,X,Y,Metadata=M,SampleMetadata=S) passes metadata.
    %   fitCalibration(OBJ,XTRAIN,YTRAIN,XCAL,YCAL,Metadata=M,
    %   CalibrationMetadata=MC,CalibrationGroups=G) uses your own split.
    %   predictInterval(FITTED,X,Coverage=C) changes the coverage after fit.
    %
    %   Properties (after fit):
    %       FittedEstimator    - point model, fitted on the training part only
    %       CalibrationScores  - sorted held-out residuals (in SD units for "joint")
    %       CalibrationCount   - number of calibration rows (or groups)
    %       TrainingIndices, CalibrationIndices - the split used by fit
    %       ResponseScale, CalibrationUnit, NumTrainingRows, NumCalibrationRows
    %
    %   Methods: predict (point predictions), predictInterval (fourth
    %   output: quantile and rank used), score(X,Y,SampleWeights=W) (R²).
    %
    %   Notes:
    %       The interval is unbounded (Inf) unless there are at least
    %       ceil(Coverage/(1-Coverage)) calibration rows: 19 for 0.95, so about
    %       80 calibration samples with the default fraction.
    %       The point model sees only 1 - CalibrationFraction of the data.
    %       Intervals have the same width for every sample.
    %       The default ESTIMATOR is PLS() with two LVs, mean-centred (Scale=false).
    %       Guide: docs/UNCERTAINTY.md.
    %
    %   References:
    %       Papadopoulos, H., Proedrou, K., Vovk, V. and Gammerman, A. (2002).
    %         Inductive confidence machines for regression. In: Machine Learning:
    %         ECML 2002, LNCS 2430, Springer, 345-356.
    %       Vovk, V., Gammerman, A. and Shafer, G. (2005). Algorithmic Learning
    %         in a Random World. Springer.
    %       Lei, J., G'Sell, M., Rinaldo, A., Tibshirani, R.J. and Wasserman, L.
    %         (2018). Distribution-free predictive inference for regression. J.
    %         Am. Stat. Assoc. 113, 1094-1111.
    %       Method="joint" (maximum of SD-scaled residuals over responses) and
    %       GroupField (one score per group) are PATworks extensions of the
    %       single-response method.
    %
    %   Example:
    %       d = patworks.datasets.load("tablets");
    %       pls = patworks.regression.PLS(NumComponents=5);
    %       model = fit(patworks.regression.SplitConformalRegressor(pls, Coverage=0.9), d.role("calibration"));
    %       test = d.role("test").where("Instrument", 1);
    %       [lo, hi] = predictInterval(model, test);
    %       fprintf("Test coverage %.2f, width %.1f mg\n", mean(test.Y >= lo & test.Y <= hi), mean(hi - lo));
    %
    %   See also patworks.regression.PredictionEnsemble,
    %   patworks.modelSelection.bootstrapPLS, patworks.modelSelection.nestedValidate

    properties (SetAccess = private)
        Estimator
        Coverage = 0.95
        Method = "marginal"
        CalibrationFraction = 0.25
        Seed = 2300
        GroupField = ""
        SampleMetadataFields = strings(0, 1)
        FittedEstimator = []
        IsFitted = false
        NumFeaturesIn = 0
        NumResponses = 0
        TrainingIndices = []
        CalibrationIndices = []
        CalibrationScores = []
        CalibrationCount = 0
        NumTrainingRows = 0
        NumCalibrationRows = 0
        CalibrationUnit = "rows"
        ResponseScale = []
    end

    methods
        function obj = SplitConformalRegressor(estimator, options)
            arguments
                estimator = patworks.regression.PLS()
                options.Coverage (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeGreaterThan(options.Coverage,0),mustBeLessThan(options.Coverage,1)} = 0.95
                options.Method {mustBeTextScalar,mustBeMember(options.Method,["marginal","joint"])} = "marginal"
                options.CalibrationFraction (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeGreaterThan(options.CalibrationFraction,0),mustBeLessThan(options.CalibrationFraction,1)} = 0.25
                options.Seed (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative,mustBeLessThanOrEqual(options.Seed,4294967295)} = 2300
                options.GroupField {mustBeTextScalar} = ""
                options.SampleMetadataFields = strings(0, 1)
            end
            if isa(estimator, 'handle')
                error('patworks:regression:ConformalEstimator', 'Supply an unfitted value estimator.');
            end
            patworks.modelSelection.internal.validateEstimator(estimator);
            obj.Estimator = estimator;
            obj.Coverage = double(options.Coverage);
            obj.Method = string(options.Method);
            obj.CalibrationFraction = double(options.CalibrationFraction);
            obj.Seed = double(options.Seed);
            obj.GroupField = string(options.GroupField);
            obj.SampleMetadataFields = patworks.regression.internal.WorkflowMetadata.names(options.SampleMetadataFields);
        end

        function obj = fit(obj, X, y, options)
            %FIT - Split proper training from untouched calibration rows
            arguments
                obj (1,1) patworks.regression.SplitConformalRegressor
                X {patworks.internal.mustBeDataInput}
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
                options.SampleMetadata (1,1) {mustBeA(options.SampleMetadata,'struct')} = struct()
            end
            [X, y, options.Metadata] = patworks.internal.unwrapData(X, y, options.Metadata);
            mustBeFinite(X);
            if isempty(y)
                error('patworks:estimator:MissingResponses', ['Supply responses Y (or a SpectralData ' ...
                    'whose responses are finite and match the model''s response count).']);
            end
            mustBeNumeric(y);
            mustBeReal(y);
            mustBeFinite(y);
            X = patworks.internal.matrix(X);
            y = patworks.regression.internal.responseMatrix(y, size(X, 1));
            [static, sample, groups] = patworks.regression.internal.WorkflowMetadata.partition( ...
                options.Metadata, options.SampleMetadata, obj.SampleMetadataFields, obj.GroupField, size(X, 1));

            split = patworks.modelSelection.makeSplits(size(X, 1), Method="holdout", ...
                TestFraction=obj.CalibrationFraction, Seed=obj.Seed, Groups=groups);
            training = split.TrainIndices;
            calibration = split.TestIndices;
            trainMetadata = patworks.regression.internal.WorkflowMetadata.rows(static, sample, training);
            calMetadata = patworks.regression.internal.WorkflowMetadata.rows(static, sample, calibration);

            obj = obj.fitCalibration(X(training, :), y(training, :), X(calibration, :), y(calibration, :), ...
                Metadata=trainMetadata, CalibrationMetadata=calMetadata);
            obj.TrainingIndices = training;
            obj.CalibrationIndices = calibration;
        end

        function obj = fitCalibration(obj, Xtrain, ytrain, Xcal, ycal, options)
            %fitCalibration - Fit a point model and separately calibrate it
            arguments
                obj (1,1) patworks.regression.SplitConformalRegressor
                Xtrain {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
                ytrain {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
                Xcal {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
                ycal {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
                options.CalibrationMetadata (1,1) {mustBeA(options.CalibrationMetadata,'struct')} = struct()
                options.CalibrationGroups = []
            end
            Xtrain = patworks.internal.matrix(Xtrain);
            Xcal = patworks.internal.matrix(Xcal);
            if size(Xtrain, 2) ~= size(Xcal, 2)
                error('patworks:estimator:FeatureMismatch', 'Proper training and calibration widths must agree.');
            end
            ytrain = patworks.regression.internal.responseMatrix(ytrain, size(Xtrain, 1));
            ycal = patworks.regression.internal.responseMatrix(ycal, size(Xcal, 1), size(ytrain, 2));

            [~, ~, trainGroups] = patworks.regression.internal.WorkflowMetadata.partition( ...
                options.Metadata, struct(), obj.SampleMetadataFields, obj.GroupField, size(Xtrain, 1));
            [~, ~, calGroups] = patworks.regression.internal.WorkflowMetadata.partition( ...
                options.CalibrationMetadata, struct(), obj.SampleMetadataFields, obj.GroupField, size(Xcal, 1));
            if ~isempty(options.CalibrationGroups)
                if ~isempty(calGroups)
                    error('patworks:regression:WorkflowGroups', ...
                        'Supply calibration groups directly or through GroupField.');
                end
                calGroups = options.CalibrationGroups;
            end
            if ~isempty(trainGroups) && ~isempty(intersect(trainGroups, calGroups))
                error('patworks:regression:ConformalGroupLeakage', ...
                    'Proper training and calibration groups must be disjoint.');
            end

            obj.IsFitted = false;
            obj.FittedEstimator = obj.Estimator.fit(Xtrain, ytrain, Metadata=options.Metadata);
            predicted = checkedPrediction( ...
                obj.FittedEstimator.predict(Xcal, Metadata=options.CalibrationMetadata), ...
                size(Xcal, 1), size(ytrain, 2));

            scale = ones(1, size(ytrain, 2));
            if obj.Method == "joint"
                scale = std(ytrain, 0, 1);
                scale(~isfinite(scale) | scale <= 0) = 1;
            end
            scores = abs(ycal - predicted) ./ scale;
            if any(~isfinite(scores), 'all')
                error('patworks:regression:ConformalNumerics', ...
                    'Calibration residuals overflowed; rescale the response units.');
            end
            if obj.Method == "joint"
                scores = max(scores, [], 2);
            end

            obj.CalibrationUnit = "rows";
            if ~isempty(calGroups)
                codes = patworks.regression.internal.WorkflowMetadata.groupCodes(calGroups, size(Xcal, 1));
                grouped = zeros(max(codes), size(scores, 2));
                for column = 1:size(scores, 2)
                    grouped(:, column) = accumarray(codes, scores(:, column), [], @max);
                end
                scores = grouped;
                obj.CalibrationUnit = "groups";
            end

            obj.CalibrationScores = sort(scores, 1);
            obj.CalibrationCount = size(scores, 1);
            obj.ResponseScale = scale;
            obj.NumFeaturesIn = size(Xtrain, 2);
            obj.NumResponses = size(ytrain, 2);
            obj.NumTrainingRows = size(Xtrain, 1);
            obj.NumCalibrationRows = size(Xcal, 1);
            obj.TrainingIndices = [];
            obj.CalibrationIndices = [];
            obj.IsFitted = true;
        end

        function prediction = predict(obj, X, options)
            %PREDICT - Return proper-training point predictions
            arguments
                obj (1,1) patworks.regression.SplitConformalRegressor
                X {patworks.internal.mustBeDataInput}
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
            end
            [X, ~, options.Metadata] = patworks.internal.unwrapData(X, [], options.Metadata);
            mustBeFinite(X);
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted', 'Fit the conformal model and retain the returned value.');
            end
            X = patworks.internal.matrix(X);
            if size(X, 2) ~= obj.NumFeaturesIn
                error('patworks:estimator:FeatureMismatch', 'Input must retain the fitted variable count.');
            end
            prediction = checkedPrediction( ...
                obj.FittedEstimator.predict(X, Metadata=options.Metadata), ...
                size(X, 1), obj.NumResponses);
        end

        function [lower, upper, prediction, info] = predictInterval(obj, X, options)
            %predictInterval - Apply finite-sample calibration scores
            arguments
                obj (1,1) patworks.regression.SplitConformalRegressor
                X {patworks.internal.mustBeDataInput}
                options.Coverage (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeGreaterThan(options.Coverage,0),mustBeLessThan(options.Coverage,1)} = obj.Coverage
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
            end
            [X, ~, options.Metadata] = patworks.internal.unwrapData(X, [], options.Metadata);
            mustBeFinite(X);
            prediction = obj.predict(X, Metadata=options.Metadata);
            rank = patworks.internal.coverageRank(obj.CalibrationCount, options.Coverage);
            if rank > obj.CalibrationCount
                quantile = inf(1, size(obj.CalibrationScores, 2));
            else
                quantile = obj.CalibrationScores(rank, :);
            end
            width = quantile .* obj.ResponseScale;
            lower = prediction - width;
            upper = prediction + width;
            info = struct('Coverage', double(options.Coverage), 'Method', obj.Method, ...
                'QuantileRank', rank, 'CalibrationCount', obj.CalibrationCount, ...
                'CalibrationUnit', obj.CalibrationUnit, 'Quantiles', quantile, ...
                'Unbounded', any(isinf(quantile)));
        end

        function value = score(obj, X, y, options)
            %SCORE - Evaluate model predictions using response R2
            arguments
                obj (1,1) patworks.regression.SplitConformalRegressor
                X
                y = []
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
                options.SampleWeights = []
            end
            [X, y, metadata] = patworks.internal.unwrapData(X, y, options.Metadata, obj.NumResponses);
            if isempty(y)
                error('patworks:estimator:MissingResponses', ['Supply responses Y (or a SpectralData ' ...
                    'whose responses are finite and match the model''s response count).']);
            end
            prediction = obj.predict(X, Metadata=metadata);
            y = patworks.regression.internal.responseMatrix(y, size(prediction, 1), obj.NumResponses);
            value = patworks.metrics.r2(y, prediction, ...
                SampleWeights=options.SampleWeights, VectorAsSamples=false);
        end
    end
end

function prediction = checkedPrediction(prediction, sampleCount, targetCount)
    if ~isnumeric(prediction) || ~isreal(prediction) || ~ismatrix(prediction) || ...
            ~isequal(size(prediction), [sampleCount, targetCount]) || ...
            any(~isfinite(prediction), 'all')
        error('patworks:regression:ConformalPrediction', ...
            'The point estimator must return a finite real numeric samples-by-targets matrix.');
    end
    prediction = double(prediction);
end
