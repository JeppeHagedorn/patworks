function every = everyRoundHasGapRun(history, measured)
    %everyRoundHasGapRun - Did every round so far fill the largest gap?
    %   EVERY = everyRoundHasGapRun(HISTORY, MEASURED) is true when each round
    %   that was added to a plan had a gap run (see gapRun) and this run has a
    %   result. Then false advice to stop was rarer in simulations. HISTORY is
    %   plan.History of addRuns, or [], and MEASURED holds the IDs of the runs
    %   with a result.
    %
    %   Passed over are the first round of the plan, suggested rounds that rest on
    %   no model (they complete the first runs) and confirmation runs: they do not
    %   search. Runs of one's own count as a round without a gap run. EVERY is
    %   false when no round is left.
    %
    %   See also stopAdvice, suggestionText, patworks.doe.addRuns
    every = false;
    if isempty(history) || ~isfield(history, 'GapRun'), return; end
    history = reshape(history, 1, []);
    types = arrayfun(@(entry) string(entry.Type), history);
    isFirst = [history.RoundNumber] == 1 | ...
        (types == "suggested" & arrayfun(@(entry) isempty(entry.Predicted), history));
    added = history(types ~= "confirmation" & ~isFirst);
    every = ~isempty(added) && all(ismember([added.GapRun], measured));
end
