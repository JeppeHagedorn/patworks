classdef ParallelFoldEstimator
    %ParallelFoldEstimator - Exercise independent fold execution contracts

    properties (SetAccess=private)
        IsFitted = false
        FitCount = 0
        TrainingRows = []
        TrainingResponses = []
        FitMetadata = struct()
        Prediction = []
        InnerExecution = struct()
        Offset = 0
        ProbeNested = false
        FailByHeldOutRow = false
        Randomize = false
        RandomDraw = NaN
    end

    methods
        function obj = ParallelFoldEstimator(options)
            arguments
                options.Offset = 0
                options.ProbeNested = false
                options.FailByHeldOutRow = false
                options.Randomize = false
            end
            obj.Offset = options.Offset;
            obj.ProbeNested = options.ProbeNested;
            obj.FailByHeldOutRow = options.FailByHeldOutRow;
            obj.Randomize = options.Randomize;
        end

        function obj = fit(obj,X,y,options)
            arguments
                obj
                X
                y
                options.Metadata = struct()
            end
            validateMetadata(X,options.Metadata);
            if obj.FailByHeldOutRow && ~ismember(1,X(:,1))
                pause(.05);
                error('support:ParallelFirstFold','Deliberate first fold failure.');
            elseif obj.FailByHeldOutRow && ~ismember(2,X(:,1))
                error('support:ParallelSecondFold','Deliberate second fold failure.');
            end
            obj.TrainingRows = X(:,1);
            obj.TrainingResponses = y;
            obj.FitMetadata = options.Metadata;
            obj.FitCount = obj.FitCount+1;
            if isnumeric(y)
                obj.Prediction = mean(y,1)+obj.Offset;
            else
                obj.Prediction = y(1,:);
            end
            if obj.Randomize
                obj.RandomDraw = rand();
                obj.Prediction = obj.Prediction+obj.RandomDraw;
            end
            if obj.ProbeNested
                obj.InnerExecution = patworks.internal.parallelPlan(4, ...
                    NJobs=6,WorkEstimate=1e8,TaskName="fold estimator probe");
            end
            obj.IsFitted = true;
        end

        function predicted = predict(obj,X,options)
            arguments
                obj
                X
                options.Metadata = struct()
            end
            validateMetadata(X,options.Metadata);
            predicted = repmat(obj.Prediction,size(X,1),1);
        end

        function value = score(obj,X,y,options)
            arguments
                obj
                X
                y
                options.SampleWeight = []
                options.Metadata = struct()
            end
            predicted = obj.predict(X,Metadata=options.Metadata);
            value = patworks.metrics.evaluate(y,predicted,Metric="rmse", ...
                SampleWeights=options.SampleWeight,VectorAsSamples=false);
        end
    end
end

function validateMetadata(X,metadata)
    if isfield(metadata,'IDs') && ...
            ~isequal(metadata.IDs,uint64(9007199254740992)+uint64(X(:,1)))
        error('support:ParallelMetadataRows','Exact row IDs are misaligned.');
    end
    if isfield(metadata,'Tensor') && ...
            (~isequal(size(metadata.Tensor),[size(X,1),2,2]) || ...
            ~isequal(metadata.Tensor(:,1,1),X(:,1)))
        error('support:ParallelMetadataTensor','N-D metadata rows are misaligned.');
    end
    if isfield(metadata,'ReferenceRows') && ...
            size(metadata.ReferenceRows,1)~=metadata.OriginalCount
        error('support:ParallelMetadataStatic','Static metadata was sliced.');
    end
end
