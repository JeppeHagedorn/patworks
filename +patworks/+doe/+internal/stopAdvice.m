function [advised, previous, whyNot] = stopAdvice(chance, question, goals, numFactors, facts)
    %stopAdvice - Does the rule for stopping hold after this round?
    %   [ADVISED, PREVIOUS, WHYNOT] = stopAdvice(CHANCE, QUESTION, GOALS,
    %   NUMFACTORS, FACTS) applies the rule of suggestRuns. CHANCE is the output
    %   of stopChance, QUESTION the question of this call as suggestRuns stores it,
    %   GOALS the output of goalSettings, and NUMFACTORS the number of factors, a
    %   mixture counted as its parts minus one. FACTS is a scalar struct:
    %       GainIsGiven  - did the user name the gain?
    %       HasPlan      - do the runs belong to a plan?
    %       History      - plan.History of addRuns, or []
    %       ResultRounds - numbers of the rounds that have a result (row)
    %       IsWaiting    - has the last round no result yet?
    %       LimitsMet    - does the recommended setting keep all limits with the
    %                      chance that was asked for?
    %       Confirmed    - what the confirmation runs made since the last
    %                      suggested round say: "agrees", "differs" (from the
    %                      model), "limit" (they agree but break a limit),
    %                      "incomplete" (they agree so far, but a response has no
    %                      result yet), or "" without such runs
    %       IsTrusted    - false when the results of several rounds were unlike
    %                      the predictions, or the model predicts no better than
    %                      the average
    %
    %   WHYNOT is "" when this question can get the advice, else a sentence that
    %   says what is in the way: it was tested only for one response to maximize
    %   or minimize, at most one other response with limits, up to 6 factors, and
    %   up to 3 with limits.
    %   PREVIOUS is the chance that the plan stores for the last round of the type
    %   "suggested": it was computed before that round was made. It is NaN when
    %   there is none, when it belongs to another question (goals, limits, gain,
    %   condition, ...), and when no result has come since. Rounds of another type
    %   are passed over.
    %   ADVISED is true when WHYNOT is "", CHANCE and PREVIOUS are both at least
    %   0.95, and nothing in FACTS speaks against it.
    %
    %   See also stopChance, suggestionText, rangeCheck, patworks.doe.suggestRuns
    whyNot = notTested(goals, numFactors);
    if whyNot == "" && ~facts.GainIsGiven
        whyNot = "For advice on when to stop, set WorthwhileGain: the smallest improvement " + ...
            "that is worth more runs to you.";
    elseif whyNot == "" && ~facts.HasPlan
        whyNot = "Advice to stop needs two rounds in a row, and only a plan remembers the " + ...
            "round before: begin one with addRuns.";
    end

    previous = NaN;
    history = reshape(facts.History, 1, []);
    if ~isempty(history)
        types = arrayfun(@(entry) string(entry.Type), history);
        last = find(types == "suggested", 1, 'last');
        if ~isempty(last) && isequaln(history(last).Question, question) && ...
                any(facts.ResultRounds >= history(last).RoundNumber)
            previous = history(last).StopChance;
        end
    end
    advised = whyNot == "" && chance >= 0.95 && previous >= 0.95 && ~facts.IsWaiting && ...
        facts.LimitsMet && facts.IsTrusted && ~ismember(facts.Confirmed, ["differs", "limit"]);
end

function text = notTested(goals, numFactors)
    withGoal = ismember(goals.Kind, ["maximize", "minimize", "target"]);
    text = "";
    if ~any(withGoal)
        text = "With limits only there is no advice to stop: judge the chances of the limits.";
    elseif nnz(withGoal) > 1
        text = "A stopping rule for several goals has not been tested.";
    elseif goals.Kind(withGoal) == "target"
        text = "A stopping rule for a target has not been tested.";
    elseif nnz(goals.Limited & ~withGoal) > 1
        text = "A stopping rule for limits on several other responses has not been tested.";
    elseif numFactors > 6
        text = "A stopping rule for more than 6 factors has not been tested.";
    elseif any(goals.Limited) && numFactors > 3
        text = "A stopping rule for more than 3 factors with limits has not been tested.";
    end
end
