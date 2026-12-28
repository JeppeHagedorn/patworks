function drawn = conditionOnDraws(fit, unit, labels, numDraws, seed, equalSets)
    %conditionOnDraws - Draw the true values at the runs and prepare what follows
    %   DRAWN = conditionOnDraws(FIT, UNIT, LABELS, NUMDRAWS, SEED, EQUALSETS)
    %   draws the true response of FIT (see fitProcess) NUMDRAWS times at the
    %   settings with the coordinates UNIT and LABELS (see processCoordinates):
    %   all runs, with those that have no result yet. givenDraws then tells what
    %   the response is elsewhere if a draw is true. No setting may be listed
    %   twice, and every run with a result must be among them.
    %
    %   EQUALSETS false deals the parameter sets out in proportion to their
    %   weights (dealSets), so that all draws count equally. EQUALSETS true gives
    %   every set the same number of draws, and the weights count in the average;
    %   NUMDRAWS must then be a multiple of the number of sets.
    %
    %   DRAWN is the output of conditionOnValues. Its field Weight holds the
    %   weight of every draw; the weights add up to one. SEED fixes all numbers:
    %   settings added at the end leave the earlier columns of DRAWN.Values
    %   unchanged up to the small term on the diagonal.
    %
    %   Reference:
    %       Letham, B., Karrer, B., Ottoni, G. and Bakshy, E. (2019). Constrained
    %         Bayesian optimization with noisy experiments. Bayesian Analysis 14,
    %         495-519.
    %
    %   See also conditionOnValues, givenDraws, processDraws, noisyImprovement
    numSets = numel(fit.Weight);
    if equalSets
        sets = repelem((1:numSets).', numDraws/numSets);
    else
        sets = patworks.doe.internal.dealSets(fit.Weight, numDraws, seed);
    end
    [values, sets, extra] = patworks.doe.internal.processDraws( ...
        fit, unit, labels, numDraws, seed, sets);
    weight = repmat(1/numDraws, numDraws, 1);
    if equalSets, weight = fit.Weight(sets)*(numSets/numDraws); end
    drawn = patworks.doe.internal.conditionOnValues(fit, unit, labels, values, sets, extra);
    drawn.Weight = weight;
end
