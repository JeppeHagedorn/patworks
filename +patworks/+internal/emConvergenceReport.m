function report = emConvergenceReport(model)
    %emConvergenceReport - Convergence of every MissingX="em" stage of a fitted model
    %   REPORT = emConvergenceReport(MODEL) returns one row (a K-by-1 struct
    %   array) per PCA, PLS or PLSDA stage of the fitted MODEL that was
    %   built with MissingX="em": MODEL itself, or the steps of a Pipeline
    %   (nested Pipelines included). A stage whose calibration X had no NaN
    %   is listed with Converged=true and NumIterations=0. Other models give
    %   a 0-by-1 struct with the same fields.
    %
    %   Fields: Stage (step index, 1 for a bare model), Location (text for
    %   messages, e.g. "Pipeline step 1 (patworks.regression.PLS)"), Model
    %   (class name), NumComponents, Converged, TerminationReason,
    %   NumIterations, MaxIterations, LastRelativeChange, Tolerance,
    %   NumMissing, MaxAbsImputed, MaxAbsObserved.
    %
    %   See also patworks.internal.emNotConvergedMessage,
    %   patworks.modelSelection.crossValidate
    report = collect(model, "", 1);
end

function report = collect(model, prefix, stage)
    report = repmat(entry(), 0, 1);
    if isa(model, 'patworks.Pipeline')
        steps = model.Steps;
        for k = 1:numel(steps)
            report = [report; collect(steps{k}, prefix + "Pipeline step " + k + " ", k)]; %#ok<AGROW>
        end
        return
    end
    isPLS = isa(model, 'patworks.regression.PLS');
    if ~(isPLS || isa(model, 'patworks.decomposition.PCA')) || model.MissingX ~= "em"
        return
    end
    name = string(class(model));
    row = entry();
    row.Stage = stage;
    row.Model = name;
    row.Location = name;
    if strlength(prefix) > 0
        row.Location = strip(prefix) + " (" + name + ")";
    end
    if isPLS
        row.NumComponents = double(model.NumComponents);
    else
        row.NumComponents = double(model.NumComponentsFitted);
    end
    row.Converged = logical(model.Converged);
    row.TerminationReason = string(model.TerminationReason);
    row.NumIterations = double(model.NumIterations);
    row.MaxIterations = double(model.MaxIterations);
    row.LastRelativeChange = double(model.LastRelativeChange);
    row.Tolerance = double(model.Tolerance);
    row.NumMissing = double(model.NumMissing);
    row.MaxAbsImputed = double(model.MaxAbsImputed);
    row.MaxAbsObserved = double(model.MaxAbsObserved);
    report = row;
end

function row = entry()
    row = struct('Stage', 0, 'Location', "", 'Model', "", 'NumComponents', 0, ...
        'Converged', false, 'TerminationReason', "", 'NumIterations', 0, ...
        'MaxIterations', 0, 'LastRelativeChange', 0, 'Tolerance', 0, ...
        'NumMissing', 0, 'MaxAbsImputed', 0, 'MaxAbsObserved', 0);
end
