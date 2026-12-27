function [structure, errors] = planErrors(plan)
    %planErrors - Error structure that a plan was made for
    %   [STRUCTURE, ERRORS] = planErrors(PLAN) returns the field
    %   PLAN.ErrorStructure and, for a plan with whole plots or block effects,
    %   the output of errorStructure for its runs. ERRORS is [] for every other
    %   plan. A plan without the field, made by version 1.2.0 or by hand, has
    %   independent errors.
    %
    %   See also errorStructure, planDiagnostics, patworks.doe.design
    structure = struct('Structured', false, 'WholePlotVarianceRatio', 0, ...
        'BlockEffects', "none", 'BlockVarianceRatio', 0);
    errors = [];
    if isfield(plan, 'ErrorStructure'), structure = plan.ErrorStructure; end
    if ~structure.Structured, return; end
    numRuns = height(plan.PhysicalRuns);
    plots = []; blocks = [];
    if ~isempty(plan.WholePlots)
        plots = patworks.doe.internal.runLabels(plan.WholePlots, numRuns, "WholePlots");
    end
    if structure.BlockEffects ~= "none"
        blocks = patworks.doe.internal.runLabels(plan.Blocks, numRuns, "Blocks");
    end
    errors = patworks.doe.internal.errorStructure(numRuns, WholePlots=plots, Blocks=blocks, ...
        BlockEffects=structure.BlockEffects, ...
        WholePlotVarianceRatio=structure.WholePlotVarianceRatio, ...
        BlockVarianceRatio=structure.BlockVarianceRatio);
end
