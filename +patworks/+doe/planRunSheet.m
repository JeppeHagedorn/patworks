function sheet=planRunSheet(plan)
    %planRunSheet - List the planned runs in execution order
    %   SHEET = patworks.doe.planRunSheet(PLAN) returns a table with one row
    %   per run in the order the experiments should be done. Use it as the
    %   laboratory run sheet; record each measurement against its RunID.
    %
    %   Inputs:
    %       PLAN - struct from patworks.doe.design
    %
    %   Result (table, one row per run in execution order):
    %       RunID          - stable identifier of the run
    %       Block          - block label
    %       WholePlot      - number of the whole plot; only for a plan with
    %                        hard-to-change factors. Set these factors anew at
    %                        the start of every whole plot, also when the
    %                        setting does not change
    %       StandardOrder  - row of the run in PLAN.PhysicalRuns
    %       RunOrder       - execution position (1, 2, ...)
    %       RunType        - "design", "center" or "forced"
    %       ReplicateGroup, ReplicateIndex - identical settings share a group
    %       one column per factor, physical values with units
    %
    %   Example:
    %       factors = patworks.doe.FactorSchema(["Temperature","pH"], Bounds=[20 80; 4 8], Units=["degC",""]);
    %       plan = patworks.doe.design(factors, Replicates=2, Seed=42);
    %       sheet = patworks.doe.planRunSheet(plan)
    %
    %   See also design, exportPlan, joinSpectra
    arguments
        plan (1,1) struct
    end
    n=height(plan.PhysicalRuns); order=plan.RunOrder;
    if ~isequal(sort(order),(1:n).') || numel(unique(plan.RunIDs))~=n
        error('patworks:doe:RunIdentity','Plan IDs and execution order must identify every run exactly once.');
    end
    sheet=table(plan.RunIDs(order),plan.Blocks(order),order,(1:n).', ...
        plan.RunTypes(order),plan.ReplicateGroup(order),plan.ReplicateIndex(order), ...
        VariableNames={'RunID','Block','StandardOrder','RunOrder', ...
        'RunType','ReplicateGroup','ReplicateIndex'});
    if isfield(plan,'WholePlots') && ~isempty(plan.WholePlots) && ...
            ~any(plan.Schema.Names=="WholePlot")      % a factor of an older plan
        sheet=addvars(sheet,plan.WholePlots(order),After='Block',NewVariableNames='WholePlot');
    end
    numPlanColumns=width(sheet);
    sheet=[sheet,plan.PhysicalRuns(order,:)];
    sheet.Properties.VariableUnits=[repmat({''},1,numPlanColumns),cellstr(plan.Schema.Units)];
end
