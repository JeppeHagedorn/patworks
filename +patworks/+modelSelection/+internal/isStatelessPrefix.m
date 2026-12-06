function tf = isStatelessPrefix(prefix)
    %isStatelessPrefix - True when a prefix holds only unfitted row-wise stateless steps
    %   TF = isStatelessPrefix(PREFIX) is true for [] and for a transformer
    %   or Pipeline whose steps are all row-wise and stateless in the sense
    %   of describeScreeningStep (the steps screenPLS hoists across folds):
    %   applied once to all rows they give every fold the rows it would
    %   compute itself, so the batched PLS1 engine may reuse them.
    tf = true;
    if isempty(prefix)
        return
    end
    if ~isa(prefix, 'patworks.Transformer') || ~isscalar(prefix)
        tf = false;
        return
    end
    steps = {prefix};
    while ~isempty(steps)
        step = steps{1};
        steps(1) = [];
        if isa(step, 'patworks.Pipeline')
            steps = [step.Steps, steps]; %#ok<AGROW>
            continue
        end
        [~, ~, stateless] = patworks.modelSelection.internal.describeScreeningStep(step);
        if ~stateless || step.IsFitted
            tf = false;
            return
        end
    end
end
