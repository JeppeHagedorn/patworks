function [model, estimator, prefix] = unnestModel(model)
    %unnestModel - The model, its final estimator and the steps before it
    %   MODEL = unnestModel(MODEL) returns a Pipeline whose last step is
    %   itself a Pipeline with the steps of that last Pipeline in its place
    %   (repeated until the last step is no Pipeline), fitted or not and
    %   without refitting: Pipeline({SNV, Pipeline({SavGol, PLS})}) becomes
    %   Pipeline({SNV, SavGol, PLS}). It gives the same predictions, and
    %   every step but the last is preprocessing. Any other model comes back
    %   unchanged; a Pipeline before the last step stays one step.
    %
    %   [MODEL, ESTIMATOR, PREFIX] = unnestModel(MODEL) also returns the
    %   last step and the cell row of steps before it. For a model that is
    %   not a Pipeline they are the model itself and {}.
    %
    %   See also patworks.Pipeline, patworks.diagnostics.internal.modelSteps
    estimator = model;
    prefix = {};
    if isa(model, 'patworks.Pipeline')
        model = model.unnested();
        estimator = model.Steps{end};
        prefix = model.Steps(1:end-1);
    end
end
