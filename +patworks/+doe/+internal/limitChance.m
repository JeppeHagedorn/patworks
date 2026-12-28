function [chance, miss] = limitChance(fits, goals, unit, labels, newRun)
    %limitChance - Chance that all limits are kept at a setting
    %   CHANCE = limitChance(FITS, GOALS, UNIT, LABELS, NEWRUN) returns for the
    %   settings with the coordinates UNIT and LABELS the chance that every
    %   response keeps its limits in GOALS (see goalSettings): the true response
    %   when NEWRUN is false, the result of one new run in a new block when it is
    %   true. FITS is the struct array with the fit of every response.
    %
    %   [CHANCE, MISS] = limitChance(...) also returns 1 - CHANCE, which is exact
    %   where CHANCE is close to 1.
    %
    %   The chance of one response is averaged over its parameter sets. The
    %   responses count as independent given the setting, so their chances are
    %   multiplied. A response that was the same in all runs is left out: GOALS
    %   tells in OutOfReach whether it breaks its limits (see processGoals).
    %
    %   See also bestByChance, stopChance, processMoments
    logChance = zeros(size(unit, 1), 1);
    for k = find(goals.Limited & ~[fits.IsConstant])
        fit = fits(k);
        [average, variance] = patworks.doe.internal.processMoments(fit, unit, labels);
        if newRun
            variance = variance + fit.Scale^2*(fit.BlockVariance + fit.Noise).';
        end
        root = sqrt(2*variance);
        outside = (erfc((goals.Limits(k, 2) - average)./root) + ...
            erfc((average - goals.Limits(k, 1))./root))/2;
        logChance = logChance + log1p(-min(outside*fit.Weight, 1));
    end
    chance = exp(logChance);
    miss = -expm1(logChance);
end
