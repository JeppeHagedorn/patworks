function constraint = planConstraint(plan, extra, schema)
    %planConstraint - The condition of a plan, alone or with one more
    %   CONSTRAINT = planConstraint(PLAN) returns the condition that PLAN
    %   stores (Region.ConstraintFcn): the function handle given to design or
    %   addRuns, unchanged, or [] when there is none. PLAN is a plan struct. A
    %   FactorSchema and [] are taken too and have no condition.
    %
    %   CONSTRAINT = planConstraint(PLAN, EXTRA) adds the ConstraintFcn EXTRA
    %   of a call ([] for none). If both exist, CONSTRAINT allows a run only
    %   when both do. If only one exists, it comes back unchanged.
    %
    %   CONSTRAINT = planConstraint(PLAN, EXTRA, SCHEMA) also checks that PLAN
    %   has the factors of SCHEMA, for a caller that gets its factors from a
    %   model. Only the names count: a condition reads the factors by name.
    %
    %   CONSTRAINT is what feasibleRuns, regionPoints, directSearch and
    %   roundSetting take. It can be saved with the plan.
    %
    %   Errors:
    %       patworks:doe:PlanInput      - PLAN is no plan, FactorSchema or []
    %       patworks:doe:SchemaMismatch - PLAN has other factors than SCHEMA
    %       patworks:doe:Constraint     - EXTRA is no function handle; or PLAN
    %           was made with a condition that it does not hold and EXTRA is
    %           empty. Plans of version 1.2.0 only record that there was one.
    %
    %   See also feasibleRuns, patworks.doe.design
    if nargin < 2 || isempty(extra), extra = []; end
    if nargin < 3, schema = []; end
    if ~isempty(extra) && ~isa(extra, 'function_handle')
        error('patworks:doe:Constraint', 'ConstraintFcn must be a function handle.');
    end
    stored = [];
    if isstruct(plan) && isscalar(plan) && isfield(plan, 'Schema')
        factors = plan.Schema;
        [stored, isLost] = storedCondition(plan);
        if isLost && isempty(extra)
            error('patworks:doe:Constraint', ...
                ['The plan was made with a ConstraintFcn but does not hold it. Give the ' ...
                'condition again as ConstraintFcn.']);
        end
    elseif isa(plan, 'patworks.doe.FactorSchema')
        factors = plan;
    elseif isequal(plan, [])
        factors = schema;
    else
        error('patworks:doe:PlanInput', ...
            'Supply a plan of patworks.doe.design or patworks.doe.addRuns.');
    end
    if ~isempty(schema) && ~isequal(sort(factors.Names), sort(schema.Names))
        error('patworks:doe:SchemaMismatch', 'The plan has other factors than the model: %s, not %s.', ...
            strjoin(factors.Names, ", "), strjoin(schema.Names, ", "));
    end

    if isempty(stored)
        constraint = extra;
    elseif isempty(extra) || isequal(stored, extra)
        constraint = stored;
    else
        % Full names, no local function: the handle must work after loading.
        constraint = @(runs) patworks.doe.internal.feasibleRuns(stored, runs) & ...
            patworks.doe.internal.feasibleRuns(extra, runs);
    end
end

function [stored, isLost] = storedCondition(plan)
    % The handle in the plan; ISLOST when the plan had one that is not there.
    stored = [];
    if isfield(plan, 'Region') && isfield(plan.Region, 'ConstraintFcn')
        stored = plan.Region.ConstraintFcn;
    end
    isLost = ~isempty(stored) && ~isa(stored, 'function_handle');   % text of a record
    if isLost
        stored = [];
    elseif isempty(stored) && isfield(plan, 'Provenance') && ...
            isfield(plan.Provenance, 'ConstraintApplied')
        isLost = isequal(plan.Provenance.ConstraintApplied, true);
    end
end
