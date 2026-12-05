function order = candidateTaskOrder(factory, candidates, execution)
    %candidateTaskOrder - Order heavier candidate pipelines first under parfor
    %   ORDER = candidateTaskOrder(FACTORY, CANDIDATES, PLAN) estimates
    %   relative per-candidate computational cost on the client when PLAN
    %   uses parallel execution and schedules iterative steps (VSN, AsLS,
    %   AirPLS, ArPLS, SVM, RobustPCA/PLS) first to prevent hybrid-CPU
    %   tail stragglers while preserving stable tie order.
    %
    %   See also executeTasks, parallelPlan
    n = numel(candidates);
    order = 1:n;
    if execution.Method ~= "parallel" || n <= 2
        return
    end
    savedStream = RandStream.getGlobalStream();
    savedState = savedStream.State;
    restoreRng = onCleanup(@() restoreStream(savedStream, savedState));
    weights = ones(n, 1);
    for idx = 1:n
        try
            obj = factory(candidates(idx));
            weights(idx) = estimateStepWeight(obj);
        catch
            weights(idx) = 1;
        end
    end
    if any(weights ~= weights(1))
        [~, order] = sort(weights, 'descend');
        order = reshape(order, 1, []);
    end
end

function w = estimateStepWeight(obj)
    if isempty(obj)
        w = 0.5;
        return
    end
    if isa(obj, 'patworks.Pipeline')
        w = 0;
        for s = 1:numel(obj.Steps)
            w = w + estimateStepWeight(obj.Steps{s});
        end
        return
    end
    if isa(obj, 'patworks.compose.ColumnTransformer')
        w = 0;
        for b = 1:size(obj.Branches, 1)
            w = w + estimateStepWeight(obj.Branches{b, 2});
        end
        return
    end
    if isa(obj, 'patworks.compose.FeatureUnion')
        w = 0;
        for b = 1:size(obj.Transformers, 1)
            w = w + estimateStepWeight(obj.Transformers{b, 2});
        end
        return
    end
    cls = string(class(obj));
    if endsWith(cls, ".VSN")
        w = 60;
    elseif endsWith(cls, [".AsLS", ".AirPLS", ".ArPLS", ".RobustPCA", ".RobustPLS", ".SVMDA", ".MatlabEstimator"])
        w = 30;
    elseif endsWith(cls, [".HuberPLS", ".WhittakerFilter", ".EMSC", ".RubberbandBaseline", ".ModifiedSincFilter", ".HampelFilter"])
        w = 8;
    else
        w = 1;
    end
end

function restoreStream(stream, state)
    stream.State = state;
    RandStream.setGlobalStream(stream);
end
