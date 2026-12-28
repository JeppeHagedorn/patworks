function [score, chance] = expectedScore(fits, goals, limitChance, unit, labels)
    %expectedScore - How good a setting is as the recommended one
    %   [SCORE, CHANCE] = expectedScore(FITS, GOALS, LIMITCHANCE, UNIT, LABELS)
    %   scores the settings with the coordinates UNIT and LABELS by what is
    %   expected of the true response there. CHANCE is the chance that all limits
    %   are kept (see limitChance). GOALS is the output of processGoals. A
    %   setting is better in this order:
    %       1. CHANCE is at least LIMITCHANCE. Among these the expected goal
    %          decides: the mean for "maximize" and "minimize", the expected
    %          distance to a target, and with several goals the desirability of
    %          the means, where the mean of a response with a target is taken as
    %          far from the target as its expected distance.
    %       2. A larger CHANCE.
    %       3. Where CHANCE is below 1e-4: a smaller violation by the means.
    %   With limits only, CHANCE decides at once; LIMITCHANCE plays no part.
    %
    %   The expected distance matters: many settings can have their mean exactly
    %   on target, and only some of them are well known.
    %
    %   See also bestByChance, limitChance, expectedDistance
    number = size(unit, 1);
    isLimited = goals.Limited & ~[fits.IsConstant];
    chance = ones(number, 1);
    miss = zeros(number, 1);
    if any(isLimited)
        [chance, miss] = patworks.doe.internal.limitChance(fits, goals, unit, labels, false);
    end
    if goals.Main > 0
        k = goals.Main;
        if goals.Kind(k) == "target"
            value = -distanceTo(fits(k), goals.Targets(k), unit, labels);
        else
            value = patworks.doe.internal.goalValue(goals, k, ...
                patworks.doe.internal.processPrediction(fits(k), unit, labels, 0));
        end
        score = (value - goals.Lowest)/max(goals.Range(k), realmin);
        if fits(k).IsConstant, score = zeros(number, 1); end
    elseif goals.HasGoal
        average = patworks.doe.internal.processPrediction(fits, unit, labels, 0);
        for k = find(goals.Kind == "target" & ~[fits.IsConstant])
            apart = distanceTo(fits(k), goals.Targets(k), unit, labels);
            apart(average(:, k) < goals.Targets(k)) = -apart(average(:, k) < goals.Targets(k));
            average(:, k) = goals.Targets(k) + apart;
        end
        free = goals;                            % CHANCE takes care of the limits
        free.Limits = repmat([-Inf Inf], numel(fits), 1);
        score = patworks.doe.internal.scoreOfValues(free, average, average, average, [], ...
            zeros(1, numel(fits)));
    else
        % As CHANCE, but it still tells settings apart whose chance is close to 1.
        score = log(max(chance, realmin)) - log(max(miss, realmin));
    end

    % Settings that keep the limits too rarely are worse than all others. The
    % scores above lie between about -100 and 700.
    if goals.HasGoal
        rare = chance < limitChance;
        score(rare) = chance(rare) - 1000;
    end
    unlikely = find(chance < 1e-4);
    if ~isempty(unlikely)
        violation = zeros(numel(unlikely), 1);
        for k = find(isLimited)
            average = patworks.doe.internal.processPrediction(fits(k), ...
                unit(unlikely, :), labels(unlikely, :), 0);
            violation = max(violation, max(goals.Limits(k, 1) - average, ...
                average - goals.Limits(k, 2))/goals.Range(k));
        end
        score(unlikely) = -1001 - violation;
    end
end

function apart = distanceTo(fit, target, unit, labels)
    [average, variance] = patworks.doe.internal.processMoments(fit, unit, labels);
    apart = patworks.doe.internal.expectedDistance(average, sqrt(variance), target)*fit.Weight;
end
