function plan = fastPLS1Template(template, X, Y)
    %fastPLS1Template - Decide whether a fit can use the batched PLS1 engines
    %   PLAN = fastPLS1Template(TEMPLATE, X, Y) checks the guards of the
    %   batched PLS1 resampling engines (docs/PERFORMANCE.md) once, outside
    %   any resampling loop:
    %       - the switch patworks.internal.fastPLS1 is on;
    %       - TEMPLATE is a patworks.regression.PLS (not a subclass such as
    %         PLSDA) with Algorithm 1 ("ikpls1", the default), DType "double"
    %         and MissingX "error", or a Pipeline ending in one whose earlier
    %         steps are all row-wise and stateless (the steps screenPLS hoists
    %         across folds, describeScreeningStep): such steps give the same
    %         rows whichever samples they see, so they are applied once to
    %         all rows; any step that learns from the data (MSC, scaling,
    %         OSC, selectors, ...) keeps the existing path;
    %       - X is a real double matrix and Y one real double column,
    %         both finite (pass Y = [] to skip the response checks).
    %   PLAN fields: Eligible, Reason ("" when eligible), Prefix (cell of
    %   the stateless steps, in order), Model (the PLS), NumComponents,
    %   Scale.

    plan = struct('Eligible', false, 'Reason', "", 'Prefix', {{}}, ...
        'Model', [], 'NumComponents', 0, 'Scale', false);
    if ~patworks.internal.fastPLS1()
        plan.Reason = "switched off";
        return
    end
    steps = {template};
    if isa(template, 'patworks.Pipeline')
        steps = flattenSteps(template);
    end
    model = steps{end};
    if ~strcmp(class(model), 'patworks.regression.PLS')
        plan.Reason = "not a plain PLS";
        return
    end
    algorithm = model.Algorithm;
    if ~isnumeric(algorithm) || algorithm ~= 1 || model.DType ~= "double" || ...
            model.MissingX ~= "error"
        plan.Reason = "PLS options outside the batched engine";
        return
    end
    prefix = steps(1:end - 1);
    for index = 1:numel(prefix)
        [~, ~, stateless] = patworks.modelSelection.internal.describeScreeningStep(prefix{index});
        if ~stateless
            plan.Reason = "fitted preprocessing before the PLS";
            return
        end
    end
    if ~isa(X, 'double') || ~isreal(X) || ~ismatrix(X) || isempty(X) || ~all(isfinite(X), 'all')
        plan.Reason = "X is not a finite double matrix";
        return
    end
    if ~isempty(Y) && (~isa(Y, 'double') || ~isreal(Y) || size(Y, 2) ~= 1 || ...
            ~all(isfinite(Y), 'all'))
        plan.Reason = "not one finite double response";
        return
    end
    plan.Eligible = true;
    plan.Prefix = prefix;
    plan.Model = model;
    plan.NumComponents = model.NumComponents;
    plan.Scale = model.Scale;
end

function steps = flattenSteps(pipeline)
    steps = {};
    for index = 1:numel(pipeline.Steps)
        step = pipeline.Steps{index};
        if isa(step, 'patworks.Pipeline')
            steps = [steps, flattenSteps(step)]; %#ok<AGROW>
        else
            steps{end + 1} = step; %#ok<AGROW>
        end
    end
end
