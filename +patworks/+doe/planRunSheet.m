function sheet=planRunSheet(plan)
    %planRunSheet - Present planned experiments in execution order
    %   SHEET = planRunSheet(PLAN) returns stable RunID, Block, StandardOrder,
    %   RunOrder, run type and replicate identifiers plus physical factors.
    %   RunOrder is the execution position; StandardOrder identifies the
    %   unchanged row in PhysicalRuns. Record measured data using RunID.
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
    sheet=[sheet,plan.PhysicalRuns(order,:)];
    sheet.Properties.VariableUnits=[repmat({''},1,7),cellstr(plan.Schema.Units)];
end
