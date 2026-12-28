function near = nearRuns(unit, labels, runUnit, runLabels, share)
    %nearRuns - Which settings lie close to one of several runs
    %   NEAR = nearRuns(UNIT, LABELS, RUNUNIT, RUNLABELS, SHARE) is true (column)
    %   for a setting that differs from at least one run by no more than SHARE of
    %   the range in every numeric factor and has the same labels. Settings and
    %   runs are given by the coordinates of processCoordinates.
    %
    %   See also processCoordinates, searchRuns, bestByChance
    near = false(size(unit, 1), 1);
    for k = 1:size(runUnit, 1)
        near = near | (all(abs(unit - runUnit(k, :)) <= share + 1e-9, 2) & ...
            all(labels == runLabels(k, :), 2));
    end
end
