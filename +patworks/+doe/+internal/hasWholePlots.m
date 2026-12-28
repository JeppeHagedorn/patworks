function answer = hasWholePlots(plan)
    %hasWholePlots - Whether some factors of a plan are hard to change
    %   ANSWER = hasWholePlots(PLAN) is true for a plan struct that numbers
    %   whole plots, and for one that was made with HardToChange without
    %   numbering them: a plan of version 1.2.0, or one in standard order. Runs
    %   that share a hard-to-change setting are not independent, and their order
    %   is not free. addRuns and suggestRuns take no such plan.
    %
    %   See also patworks.doe.design, patworks.doe.addRuns
    answer = isfield(plan, 'WholePlots') && ~isempty(plan.WholePlots) || ...
        isfield(plan, 'Provenance') && isfield(plan.Provenance, 'HardToChange') && ...
        ~isempty(plan.Provenance.HardToChange);
end
