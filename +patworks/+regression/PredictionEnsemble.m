classdef PredictionEnsemble
    %PredictionEnsemble - Average the predictions of several regression models
    %   OBJ = patworks.regression.PredictionEnsemble(MEMBERS) takes a cell of
    %   two or more unfitted regressors or pipelines; FITTED = fit(OBJ,X,Y)
    %   fits each on the same calibration data and predict(FITTED,X) returns
    %   their mean, weighted mean or median. Use it when several reasonable
    %   models (other preprocessings, LV counts) disagree and you prefer not
    %   to bet on one; use a single model chosen by cross-validation
    %   (gridSearch) when one is clearly best.
    %
    %   Options:
    %       Method         - "mean" (default) or "median"
    %       Weights        - fixed nonnegative weight per member ([] = equal)
    %       CVWeighting    - weight members by 1/MSE of their out-of-fold
    %                        predictions on the calibration set (false)
    %       NumWeightFolds - folds for CVWeighting (3)
    %       Seed           - seed of the fold assignment (2300)
    %       GroupField     - metadata field with groups kept together in the
    %                        weighting folds ("" = none)
    %       SampleMetadataFields - Metadata fields that hold one row per
    %                        sample and must be subset with the rows
    %   fit(OBJ,X,Y,Metadata=M,SampleMetadata=S) passes metadata (axis,
    %   groups) to members and to the weighting folds.
    %
    %   Properties (after fit):
    %       FittedMembers - cell of fitted members
    %       MemberWeights - weight used for each member (sum 1)
    %       CVErrors      - out-of-fold MSE per member (CVWeighting only)
    %       WeightSplits  - folds used for the weights
    %
    %   Methods: predict, predictMembers (n-by-q-by-members predictions),
    %   score(X,Y,SampleWeights=W) (R²). All accept SpectralData.
    %
    %   Notes:
    %       Median combines without weights; Weights and CVWeighting cannot
    %       be combined with each other or with Method="median".
    %       NumTargets (property) is a deprecated alias of NumResponses.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       members = {patworks.regression.PLS(NumComponents=3), patworks.regression.PLS(NumComponents=5), patworks.regression.PCR(NumComponents=6)};
    %       model = fit(patworks.regression.PredictionEnsemble(members, CVWeighting=true), d.role("calibration"));
    %       disp(model.MemberWeights.')
    %       patworks.plot.predicted(model, d.role("calibration"), d.role("test"));
    %
    %   See also patworks.regression.SplitConformalRegressor,
    %   patworks.modelSelection.crossValidate, patworks.modelSelection.gridSearch

    properties (SetAccess = private)
        Members
        Method = "mean"
        Weights = []
        CVWeighting = false
        NumWeightFolds = 3
        Seed = 2300
        GroupField = ""
        SampleMetadataFields = strings(0, 1)
        FittedMembers = {}
        MemberWeights = []
        CVErrors = []
        WeightSplits = []
        IsFitted = false
        NumFeaturesIn = 0
        NumResponses = 0
    end

    methods
        function obj = PredictionEnsemble(members, options)
            arguments
                members {mustBeA(members,'cell'),mustBeVector,mustBeNonempty}
                options.Method {mustBeTextScalar,mustBeMember(options.Method,["mean","median"])} = "mean"
                options.Weights = []
                options.CVWeighting (1,1) {mustBeA(options.CVWeighting,'logical')} = false
                options.NumWeightFolds (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeGreaterThanOrEqual(options.NumWeightFolds,2)} = 3
                options.Seed (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative,mustBeLessThanOrEqual(options.Seed,4294967295)} = 2300
                options.GroupField {mustBeTextScalar} = ""
                options.SampleMetadataFields = strings(0, 1)
            end
            if numel(members) < 2
                error('patworks:regression:EnsembleMembers', ...
                    'Supply at least two unfitted regression estimators.');
            end
            for index = 1:numel(members)
                if isa(members{index}, 'handle')
                    error('patworks:regression:EnsembleMembers', ...
                        'Ensemble members must be unfitted value estimators.');
                end
                patworks.modelSelection.internal.validateEstimator(members{index});
            end

            weights = options.Weights;
            if ~isempty(weights)
                valid = isnumeric(weights) && isreal(weights) && isvector(weights) && ...
                    numel(weights) == numel(members) && ...
                    all(isfinite(weights(:)) & weights(:) >= 0) && any(weights(:) > 0);
                if ~valid
                    error('patworks:regression:EnsembleWeights', ...
                        'Weights must be finite nonnegative member weights with positive total.');
                end
                weights = double(weights(:));
                weights = weights / max(weights);
                weights = weights / sum(weights);
            end
            if (options.CVWeighting && ~isempty(weights)) || ...
                    (string(options.Method) == "median" && (options.CVWeighting || ~isempty(weights)))
                error('patworks:regression:EnsembleWeights', ...
                    'Choose median, fixed weights or CV weights without contradictory settings.');
            end

            obj.Members = reshape(members, 1, []);
            obj.Method = string(options.Method);
            obj.Weights = weights;
            obj.CVWeighting = options.CVWeighting;
            obj.NumWeightFolds = double(options.NumWeightFolds);
            obj.Seed = double(options.Seed);
            obj.GroupField = string(options.GroupField);
            obj.SampleMetadataFields = patworks.regression.internal.WorkflowMetadata.names(options.SampleMetadataFields);
        end

        function obj = fit(obj, X, y, options)
            %FIT - Learn each member and optional out-of-fold global weights
            arguments
                obj (1,1) patworks.regression.PredictionEnsemble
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

            memberCount = numel(obj.Members);
            obj.IsFitted = false;
            obj.FittedMembers = cell(1, memberCount);
            obj.CVErrors = [];
            obj.WeightSplits = [];
            obj.MemberWeights = ones(memberCount, 1) / memberCount;

            if obj.CVWeighting
                unitCount = size(X, 1);
                if ~isempty(groups)
                    unitCount = numel(unique(groups));
                end
                if unitCount < 2
                    error('patworks:regression:EnsembleGroups', ...
                        'Weight validation needs at least two samples/groups.');
                end
                splits = patworks.modelSelection.makeSplits(size(X, 1), ...
                    NumFolds=min(obj.NumWeightFolds, unitCount), Groups=groups, Seed=obj.Seed);
                errors = zeros(memberCount, 1);
                for index = 1:memberCount
                    cv = patworks.modelSelection.crossValidate(obj.Members{index}, X, y, ...
                        Splits=splits, Scoring="mse", Metadata=static, SampleMetadata=sample);
                    errors(index) = mean((cv.OutOfFoldPredictions - y).^2, 'all');
                end
                if any(~isfinite(errors))
                    error('patworks:regression:EnsembleWeights', ...
                        'Out-of-fold member errors must be finite.');
                end
                if any(errors > 0)
                    floorValue = eps(max(errors));
                    inverse = floorValue ./ max(errors, floorValue);
                    obj.MemberWeights = inverse / sum(inverse);
                end
                obj.CVErrors = errors;
                obj.WeightSplits = splits;
            elseif ~isempty(obj.Weights)
                obj.MemberWeights = obj.Weights;
            end

            metadata = patworks.regression.internal.WorkflowMetadata.rows(static, sample, (1:size(X, 1)).');
            for index = 1:memberCount
                obj.FittedMembers{index} = obj.Members{index}.fit(X, y, Metadata=metadata);
            end
            obj.NumFeaturesIn = size(X, 2);
            obj.NumResponses = size(y, 2);
            obj.IsFitted = true;
        end

        function predictions = predictMembers(obj, X, options)
            %predictMembers - Return each fitted member's numeric predictions
            arguments
                obj (1,1) patworks.regression.PredictionEnsemble
                X {patworks.internal.mustBeDataInput}
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
            end
            [X, ~, options.Metadata] = patworks.internal.unwrapData(X, [], options.Metadata);
            mustBeFinite(X);
            if ~obj.IsFitted
                error('patworks:estimator:NotFitted', 'Fit the ensemble and retain the returned value.');
            end
            X = patworks.internal.matrix(X);
            if size(X, 2) ~= obj.NumFeaturesIn
                error('patworks:estimator:FeatureMismatch', 'Input must retain the original fitted variable count.');
            end
            n = size(X, 1);
            memberCount = numel(obj.FittedMembers);
            predictions = zeros(n, obj.NumResponses, memberCount);
            for index = 1:memberCount
                value = obj.FittedMembers{index}.predict(X, Metadata=options.Metadata);
                if ~isnumeric(value) || ~isreal(value) || ...
                        ~isequal(size(value), [n, obj.NumResponses]) || any(~isfinite(value), 'all')
                    error('patworks:regression:EnsemblePrediction', ...
                        'Each member must return aligned finite numeric responses.');
                end
                predictions(:, :, index) = double(value);
            end
        end

        function prediction = predict(obj, X, options)
            %PREDICT - Aggregate fitted member predictions
            arguments
                obj (1,1) patworks.regression.PredictionEnsemble
                X
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
            end
            [X, ~, metadata] = patworks.internal.unwrapData(X, [], options.Metadata);
            predictions = obj.predictMembers(X, Metadata=metadata);
            if obj.Method == "median"
                prediction = median(predictions, 3);
            else
                prediction = sum(predictions .* reshape(obj.MemberWeights, 1, 1, []), 3);
            end
        end

        function value = score(obj, X, y, options)
            %SCORE - Evaluate fused predictions by uniformly averaged R2
            arguments
                obj (1,1) patworks.regression.PredictionEnsemble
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

    properties (Dependent, Hidden, SetAccess = private)
        NumTargets % deprecated: use NumResponses
    end

    methods
        function value = get.NumTargets(obj)
            value = obj.NumResponses;
        end

        function obj = set.NumTargets(obj, value)
            % Lets objects saved before the rename load their value.
            obj.NumResponses = value;
        end
    end
end
