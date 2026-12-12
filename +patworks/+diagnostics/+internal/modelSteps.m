function steps = modelSteps(model)
    %modelSteps - The steps of a model with nested Pipelines flattened
    %   STEPS = modelSteps(MODEL) returns a cell row: the preprocessing
    %   steps in order and the final estimator last ({MODEL} for a model
    %   that is not a Pipeline).
    %
    %   See also patworks.diagnostics.sampleDiagnostics
    if isa(model, 'patworks.Pipeline')
        steps = {};
        for k = 1:numel(model.Steps)
            steps = [steps, patworks.diagnostics.internal.modelSteps(model.Steps{k})]; %#ok<AGROW>
        end
    else
        steps = {model};
    end
end
