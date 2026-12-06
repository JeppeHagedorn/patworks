function s = pipelineSteps(model)
    %pipelineSteps - The steps of a pipeline with nested pipelines flattened
    %   S = pipelineSteps(MODEL) returns a struct with fields:
    %       Steps      - 1-by-L cell of leaf steps in order (nested
    %                    Pipelines expanded, at any depth)
    %       Group      - 1-by-L group index: 0 for a top-level step, g for a
    %                    step inside the g-th nested pipeline
    %       GroupNames - short names of the nested pipelines (stepName)
    %       IsModel    - 1-by-L, true for a final step with predict or scores
    %   A bare estimator or transformer is a one-step "pipeline".
    if isa(model, 'patworks.Pipeline')
        top = model.Steps;
    else
        top = {model};
    end
    steps = cell(1, 0);
    group = zeros(1, 0);
    names = strings(1, 0);
    for k = 1:numel(top)
        step = top{k};
        if isa(step, 'patworks.Pipeline')
            inner = flatten(step);
            names(end+1) = patworks.plot.internal.stepName(step); %#ok<AGROW>
            steps = [steps, inner]; %#ok<AGROW>
            group = [group, repmat(numel(names), 1, numel(inner))]; %#ok<AGROW>
        else
            steps{end+1} = step; %#ok<AGROW>
            group(end+1) = 0; %#ok<AGROW>
        end
    end
    isModel = false(1, numel(steps));
    if ~isempty(steps)
        last = steps{end};
        isModel(end) = isobject(last) && (ismethod(last, 'predict') || isprop(last, 'XScores'));
    end
    s = struct('Steps', {steps}, 'Group', group, 'GroupNames', names, 'IsModel', isModel);
end

function steps = flatten(pipeline)
    steps = cell(1, 0);
    for k = 1:numel(pipeline.Steps)
        step = pipeline.Steps{k};
        if isa(step, 'patworks.Pipeline')
            steps = [steps, flatten(step)]; %#ok<AGROW>
        else
            steps{end+1} = step; %#ok<AGROW>
        end
    end
end
