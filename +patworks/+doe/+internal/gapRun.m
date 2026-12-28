function [setting, coded] = gapRun(space, runs, options)
    %gapRun - Setting that fills the largest gap between the runs
    %   [SETTING, CODED] = gapRun(SPACE, RUNS) looks for the setting that brings
    %   the region closest to its nearest run. No result is used, so a second
    %   peak that the model does not expect can be found. SPACE is the output of
    %   searchFactors and RUNS the coded settings (codeMadeRuns) of all runs so
    %   far, one row each, with those that are waiting or have failed. SETTING
    %   is a one-row table of physical settings with the factors of
    %   SPACE.Factors, CODED the same in coded units.
    %
    %   Options:
    %       Failed - coded settings of failed runs: not within 2 % of the range
    %                of every factor of one (default none)
    %       Step   - rounding step per factor of SPACE.Schema, from roundingStep
    %                (default []: not rounded)
    %
    %   Method. For up to 2000 settings that cover the region evenly the distance
    %   to the nearest run is averaged. The setting among them is chosen that
    %   lowers this average most when it becomes a run, the first one of equals.
    %   This is not the setting that is farthest from all runs, which often lies
    %   in a corner. Distance is measured as in startRuns: in shares
    %   of the range of the factors, and another label adds 0.5.
    %   A setting that is rounded to an earlier run is passed over for the next
    %   best one. When every setting is taken, SETTING is [] and CODED has no
    %   rows. When the region is too small for an even sample, startRuns chooses
    %   the setting that is farthest from the runs instead. SETTING is [] too
    %   when that one is taken, or when all that startRuns tries lie next to a
    %   failed run; a search may still find others then.
    %
    %   See also searchRuns, startRuns, searchFactors
    arguments
        space (1,1) struct
        runs (:,:) double
        options.Failed (:,:) double = zeros(0, numel(space.Factors.Names))
        options.Step (1,:) double = zeros(1, 0)
    end
    schema = space.Factors;
    [runUnit, runLabels] = patworks.doe.internal.processCoordinates(schema, runs);
    [failedUnit, failedLabels] = patworks.doe.internal.processCoordinates(schema, options.Failed);
    isFree = @(values) awayFromRuns(schema, values, runUnit, runLabels, failedUnit, failedLabels);
    if ~space.IsUniform
        try
            [setting, coded] = patworks.doe.internal.startRuns(space, 1, runs, ...
                Failed=options.Failed, Step=options.Step);
            if isFree(coded), return; end
        catch failure
            if ~strcmp(failure.identifier, 'patworks:doe:NoFeasibleRuns'), rethrow(failure); end
        end
        setting = [];
        coded = zeros(0, numel(schema.Names));
        return
    end
    pool = space.Sample(1:min(2000, size(space.Sample, 1)), :);
    [unit, labels] = patworks.doe.internal.processCoordinates(schema, space.toCoded(pool));
    nearest = min([Inf(size(pool, 1), 1), distances(unit, labels, runUnit, runLabels)], [], 2);
    left = mean(min(nearest, distances(unit, labels, unit, labels)), 1);   % one column per setting
    [~, order] = sort(left);
    isLeft = ~patworks.doe.internal.nearRuns(unit, labels, failedUnit, failedLabels, 0.02);
    halfStep = halfSteps(space.Schema, options.Step);
    for j = order
        if ~isLeft(j), continue; end
        [setting, code] = patworks.doe.internal.roundToNearest(space, pool(j, :), options.Step);
        coded = space.toCoded(code);
        if isFree(coded)
            setting = space.toRuns(setting);
            return
        end
        % All settings within half a step of a taken one are rounded to it.
        isLeft(j) = false;
        isLeft(all(abs(pool - code) <= halfStep, 2)) = false;
    end
    setting = [];
    coded = zeros(0, numel(schema.Names));
end

function width = halfSteps(schema, step)
    % Half a rounding step in coded units; 0 without steps, and for labels.
    width = zeros(1, numel(schema.Types));
    if isempty(step), return; end
    isNumber = schema.Types == "continuous";
    width(isNumber) = step(isNumber)./diff(schema.Bounds(isNumber, :), 1, 2).';
    isPart = schema.Types == "mixture";
    width(isPart) = step(isPart)/2;
end

function free = awayFromRuns(schema, coded, runUnit, runLabels, failedUnit, failedLabels)
    % No run has this setting, and no failed run is near it, also after rounding.
    [unit, labels] = patworks.doe.internal.processCoordinates(schema, coded);
    free = ~patworks.doe.internal.nearRuns(unit, labels, runUnit, runLabels, 1e-6) && ...
        ~patworks.doe.internal.nearRuns(unit, labels, failedUnit, failedLabels, 0.02);
end

function apart = distances(unit, labels, otherUnit, otherLabels)
    % One row per setting of the first group, one column per setting of the other.
    apart = zeros(size(unit, 1), size(otherUnit, 1));
    for k = 1:size(unit, 2), apart = apart + (unit(:, k) - otherUnit(:, k).').^2; end
    apart = sqrt(apart);
    for k = 1:size(labels, 2), apart = apart + 0.5*(labels(:, k) ~= otherLabels(:, k).'); end
end
