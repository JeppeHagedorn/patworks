function [advice, remarks] = suggestionText(facts)
    %suggestionText - What to do now, in words
    %   [ADVICE, REMARKS] = suggestionText(FACTS) writes the text Advice of
    %   suggestRuns and, as a string column, the remarks that apply but have no
    %   room in it. It computes nothing about the experiment, so that every text
    %   can be tested by itself.
    %
    %   FACTS is a scalar struct. Always:
    %       Status    - "start", "wait", "continue", "stop" or "budget"
    %       Stage     - which case of the status:
    %                   start  "first", "lost" (runs gave no usable result) or
    %                          "equal" (all results are equal)
    %                   wait   "few" (too few results for a model) or "round"
    %                          (the last round has none)
    %                   budget "few" (MaxRuns leaves too few results for a
    %                          model), "equal", "waiting" (runs are still to
    %                          come) or ""
    %       NumNew    - runs that are returned
    %       IgnoresAdvice - was IgnoreAdvice set?
    %       MaxRuns   - or []
    %       NumOld    - runs made, waiting, failed or withdrawn
    %       NumFailed, NumWithdrawn, NumSkipped - runs in this state
    %       Waiting   - IDs of the runs without any result that are not in one of
    %                   these states
    %       LastRound - number of runs of the last round
    %       Needed    - results needed for a model
    %       Counts    - results per response (row)
    %       Reachable - results there or still to come, of the response with the
    %                   fewest
    %       HasPlan   - do the runs belong to a plan?
    %       Goals     - output of goalSettings
    %       Names, Units - of the responses (rows)
    %       Remarks   - output of suggestionRemarks: more sentences, the most
    %                   important first. At most three of them are shown; one
    %                   with "stop", "budget", several goals, or runs that did
    %                   not confirm the setting; none with "start" and "wait"
    %   With a model also:
    %       Stop      - as in the result of suggestRuns
    %       IsTrusted - see stopAdvice
    %       Best      - as in the result of suggestRuns
    %       LimitChance - the chance that was asked for
    %       Predicted, Gain - of the first suggested run (no columns without one)
    %       RunSD     - scatter of one run per response
    %       Confirmed - see stopAdvice
    %       Confirmation - table of confirmRuns, or no rows
    %       ConfirmedSetting - the setting in words
    %       GapRuns   - only for "stop". "every": each round had a run that fills
    %                   the largest gap, see everyRoundHasGapRun. Otherwise
    %                   "possible" when such rounds are possible from now on,
    %                   "off" when GapRun=false prevents it, or "no"
    %
    %   See also suggestionRemarks, stopAdvice, patworks.doe.suggestRuns
    switch facts.Status
        case "start"
            [main, room] = deal(startText(facts), 0);
        case "wait"
            [main, room] = deal(waitText(facts), 0);
        case "stop"
            [main, room] = deal(stopText(facts), 1);
        case "budget"
            [main, room] = deal(budgetText(facts), 1);
        otherwise
            main = continueText(facts);
            room = 3;
            if nnz(hasGoal(facts.Goals)) > 1 || isNotConfirmed(facts), room = 1; end
    end
    if facts.Status == "budget" && facts.Stage ~= "", room = 0; end
    if facts.NumNew > 0 && ismember(facts.Status, ["wait", "stop"])
        main = main + " " + runsWord(facts.NumNew, "The run is", "The %d runs are") + ...
            " returned because IgnoreAdvice is true.";
    end
    if facts.NumNew > 0 && ~facts.HasPlan && facts.NumOld > 0
        these = pick(facts.NumNew, "this run", "these " + facts.NumNew + " runs");
        if facts.Status == "wait" || facts.Stage == "equal"      % something else comes first
            main = main + " Put the runs you have into a plan before you add " + these + ...
                ": plan = addRuns(factors, runs), then plan = addRuns(plan, next).";
        else
            main = "Put the runs you have into a plan first: plan = addRuns(factors, runs). " + ...
                "Then add " + these + " to it: plan = addRuns(plan, next). " + main;
        end
    end
    texts = facts.Remarks.Text;
    isBefore = facts.Remarks.IsBefore;
    shown = (1:numel(texts)).' <= room;
    before = texts(shown & isBefore);
    if ~isempty(before) && keepsGoingInSpite(facts)
        before(1) = "Do not stop yet, although the model gives " + chanceWords(facts.Stop.Chance) + ...
            " that nothing is better by more than the worthwhile gain. " + before(1);
    end
    advice = strjoin([before; main; texts(shown & ~isBefore)], " ");
    remarks = texts(~shown);
end

function text = startText(facts)
    number = facts.NumNew;
    rest = "At least " + facts.Needed + " results are needed before results can guide the next runs.";
    counts = [facts.NumFailed, facts.NumWithdrawn, facts.NumSkipped];
    lost = sum(counts);
    reason = "";
    switch facts.Stage
        case "equal"
            text = "Check the measurement of " + listed(decisive(facts)) + " first: all results are equal. ";
            if number == 0
                text = text + "Equal results give no direction for the next runs.";
            else
                text = text + "If they are right, " + makeThese(number, "") + ". " + ...
                    runsWord(number, "It lies", "They are spread evenly") + ...
                    pick(number, " far from the other runs", "") + ...
                    ", because equal results give no direction.";
            end
            return
        case "lost"
            words = counts + " " + ["failed", "withdrawn", "skipped"];
            words = strjoin(words(counts > 0), ", ");
            isFailedOnly = lost == facts.NumFailed;
            if number <= lost                    % more can be missing than were lost
                text = capital(makeThese(number, "")) + " in place of ";
                if isFailedOnly
                    text = text + "the failed " + pick(lost, "one", "ones") + ". " + ...
                        runsWord(lost, "1 run", "%d runs") + " failed. ";
                else
                    text = text + pick(lost, "the one", "those") + " without a usable result (" + ...
                        words + "). ";
                end
                text = text + rest + sameReason(facts);
                return
            elseif isFailedOnly
                reason = runsWord(lost, "1 run", "%d runs") + " failed. ";
            else
                reason = runsWord(lost, "1 run has", "%d runs have") + " no usable result (" + ...
                    words + "). ";
            end
    end
    if facts.NumOld == 0
        text = capital(makeThese(number, "first ")) + ". " + reason + ...
            pick(number, "It does not use results yet.", ...
            "They are spread evenly and do not use results yet.");
    else
        text = capital(makeThese(number, "")) + " as well as the " + ...
            pick(facts.NumOld, "one that is", facts.NumOld + " that are") + " there. " + reason + ...
            rest + " " + pick(number, "It lies far from the other runs and does not use " + ...
            "results yet.", "They are spread evenly and do not use results yet.");
    end
    if facts.Stage == "lost", text = text + sameReason(facts); end
end

function text = sameReason(facts)
    text = "";
    if facts.NumFailed > 1
        text = " If they failed for the same reason, change the ranges or the procedure first.";
    end
end

function text = waitText(facts)
    if facts.Stage == "round"
        text = "Add the results of the last round first. ";
        if facts.LastRound == 1
            text = text + "Its run has no result yet.";
        else
            text = text + "None of its " + facts.LastRound + " runs has a result yet.";
        end
        if ~isempty(facts.MaxRuns) && facts.NumOld >= facts.MaxRuns
            text = text + " All " + facts.MaxRuns + " runs are planned; for more, raise MaxRuns.";
        elseif ~facts.IgnoresAdvice
            text = text + " If you want more runs before that, set IgnoreAdvice=true.";
        end
        return
    end
    [fewest, k] = min(facts.Counts);
    text = "Add the missing results first. " + fewest + " of " + facts.NumOld + " runs " + ...
        pick(fewest, "has", "have") + " a usable result for " + facts.Names(k) + "; at least " + ...
        facts.Needed + " are needed. If a run will not be made, write skipped in the column State " + ...
        "of the sheet. If it was made but gave no result, write failed.";
end

function text = budgetText(facts)
    number = "All " + facts.MaxRuns + " runs are used";
    switch facts.Stage
        case "few"
            if facts.NumOld < facts.MaxRuns
                possible = facts.Reachable + facts.MaxRuns - facts.NumOld;
                text = "Raise MaxRuns first. With MaxRuns=" + facts.MaxRuns + " at most " + ...
                    possible + pick(possible, " result is", " results are") + " possible; at least " + ...
                    facts.Needed + " are needed before results can guide the next runs.";
                return
            end
            text = "Raise MaxRuns to get more runs. " + number + ", but only " + min(facts.Counts) + ...
                pick(min(facts.Counts), " has a usable result", " have usable results") + ...
                "; at least " + facts.Needed + " are needed. If results are only missing from the " + ...
                "sheet, add them first.";
            return
        case "equal"
            text = "Check the measurement of " + listed(decisive(facts)) + ...
                ": all results are equal. " + number + "; to search further, raise MaxRuns.";
            return
        case "waiting"
            count = numel(facts.Waiting);
            text = "Add the missing results first. All " + facts.MaxRuns + " runs are planned, and " + ...
                count + " of them " + pick(count, "has", "have") + " no result yet. Then ask again; " + ...
                "Best, the setting recommended now, may change.";
            return
    end
    if facts.Confirmed == "agrees"
        text = confirmedText(facts);
    elseif facts.Confirmed == "incomplete"
        text = incompleteText(facts) + " Then ask again. " + number + ".";
    elseif isNotConfirmed(facts)
        text = notConfirmedText(facts) + " " + number + ": raise MaxRuns to go on.";
    elseif facts.Best.LimitsMet
        text = "Confirm Best, the setting recommended now, with 3 new runs, beyond the " + ...
            facts.MaxRuns + " allowed. " + number + ". " + spaced(chanceText(facts, false)) + ...
            "To search further instead, raise MaxRuns.";
    else
        text = number + ". To search further, raise MaxRuns.";
    end
end

function text = stopText(facts)
    if facts.Confirmed == "agrees"
        text = confirmedText(facts);
        return
    elseif facts.Confirmed == "incomplete"
        text = incompleteText(facts) + " Then ask again.";
        return
    end
    peak = "peak";
    if any(facts.Goals.Kind == "minimize"), peak = "low point"; end
    text = "Stopping is reasonable. Make 3 new runs at Best, the setting recommended now, and " + ...
        "compare them with confirmRuns. ";
    if any(facts.Goals.Limited)
        names = facts.Names(facts.Goals.Limited);
        text = text + "Check " + listed(names) + " in these runs too: the chance that Best keeps " + ...
            pick(numel(names), "its limit", "all limits") + " is " + ...
            percent(facts.Best.LimitChance) + " for the average of many runs and " + ...
            percent(facts.Best.NewRunLimitChance) + " for one run. If they break the limit, do " + ...
            "not use Best; add the results and ask for the next runs. ";
    end
    sentence = chanceText(facts, false);
    text = text + extractBefore(sentence, strlength(sentence)) + "; the round before it was " + percent(facts.Stop.Previous) + ...
        ". This is a judgement of the model, not a proof. " + falseStops(facts, peak) + ...
        " If a second " + peak + " is plausible, runs of your own in the largest gaps can look " + ...
        "for it, but they do not rule it out.";
end

function text = falseStops(facts, peak)
    % How often such advice was wrong in simulations, and what makes it rarer.
    % With a limit only single runs without shifts between days were simulated.
    gapRuns = facts.GapRuns;
    number = "5 to 10";
    if gapRuns == "every", number = "fewer than 5"; end
    simulations = "In simulations ";
    if any(facts.Goals.Limited), simulations = "In simulations without limits "; end
    text = simulations + number + " of 100 such stops were wrong, most of them because a " + ...
        "second " + peak + " had been missed, and then often by a lot.";
    if gapRuns == "possible"
        text = text + " Rounds of 3 or more runs keep one run for the largest gap and make this rarer.";
    elseif gapRuns == "off"
        text = text + " Rounds of 3 or more runs with GapRun=true keep one run for the largest gap " + ...
            "and make this rarer.";
    end
end

function text = continueText(facts)
    number = facts.NumNew;
    goals = facts.Goals;
    text = "";
    if isNotConfirmed(facts)
        text = notConfirmedText(facts);
        if number > 0
            text = text + " Then " + makeThese(number, "") + ", which already " + ...
                pick(number, "uses", "use") + " the new results.";
        end
        return
    end
    if facts.Confirmed == "agrees", text = agreement(facts) + " "; end
    if facts.Confirmed == "incomplete", text = incompleteText(facts) + " "; end

    lead = text;
    isFirstTime = facts.Stop.GainIsGiven && facts.Stop.WhyNot == "" && facts.IsTrusted && ...
        facts.Best.LimitsMet && facts.Stop.Chance >= 0.95 && ~(facts.Stop.Previous >= 0.95);
    if isFirstTime && number > 0
        text = text + "Make one more round of " + runsWord(number, "1 run", "%d runs") + ...
            ", then add " + pick(number, "its result", "the results") + ". ";
    elseif number > 0
        text = text + capital(makeThese(number, "")) + ", then add " + ...
            pick(number, "its result", "their results") + ". ";
    end

    if ~any(hasGoal(goals))
        if ~facts.Best.LimitsMet
            text = strip(text);
            if text == "", text = "No runs were asked for."; end
            return
        end
        text = lead + "Decide whether these chances are enough for you. " + limitsText(facts) + ...
            " If that is enough, confirm Best with 3 new runs.";
        if number > 0
            text = text + " If not, " + makeThese(number, "") + ", expected to lie further inside " + ...
                "the limits.";
        end
        text = text + " For a product where every batch must pass, look at the " + ...
            percent(facts.Best.NewRunLimitChance) + ".";
        return
    end
    if nnz(hasGoal(goals)) > 1
        if number > 0
            text = text + "Expected at " + pick(number, "this run", "run 1") + ": " + ...
                valuesText(facts, facts.Predicted) + ". ";
        end
        text = text + "Expected at Best, the setting recommended now: " + ...
            valuesText(facts, facts.Best.Predicted) + ". " + spaced(chanceText(facts, false)) + ...
            "Compare these gains with the cost of a run and decide yourself when to stop; a " + ...
            "stopping rule for several goals has not been tested.";
        return
    end

    text = text + spaced(chanceText(facts, true));
    if isFirstTime
        text = text + "If the next round gives at least 95 % again, stopping is reasonable.";
        return
    end
    if number > 0 && facts.Best.LimitsMet
        k = find(hasGoal(goals));
        if facts.Gain < 0.01*facts.RunSD(k)
            text = text + pick(number, "This run", "Run 1") + " is expected to gain next to nothing. ";
        else
            text = text + pick(number, "This run", "Run 1") + " is expected to gain " + ...
                patworks.doe.internal.amountText(round(facts.Gain, 2, 'significant'), ...
                facts.Units(k)) + " on average, counting a worse result as " + ...
                "zero; a single run can also come out worse. ";
        end
    end
    if startsWith(facts.Stop.WhyNot, "A stopping rule")
        text = text + "Decide yourself when to stop. ";
    end
    if facts.HasPlan || number == 0 || ~startsWith(facts.Stop.WhyNot, "Advice")
        text = text + facts.Stop.WhyNot;         % else said at the beginning
    end
    text = strip(text);
end

function text = chanceText(facts, explains)
    % The sentence with the chance that nothing is better. "" without one.
    chance = facts.Stop.Chance;
    text = "";
    if isnan(chance), return; end
    goals = facts.Goals;
    rows = find(hasGoal(goals));
    amounts = strings(1, 0);
    for k = rows
        if facts.Stop.WorthwhileGain(k) > 0
            amounts(end+1) = patworks.doe.internal.amountText( ...
                facts.Stop.WorthwhileGain(k), facts.Units(k), facts.Names(k)); %#ok<AGROW> few
        end
    end
    best = "Best";
    if explains, best = "Best, the setting recommended now,"; end
    text = "The model gives " + chanceWords(chance) + " that ";
    amount = listed(amounts, "or");
    if ~isscalar(rows)
        text = text + "no setting is better overall and also better by more than " + amount;
        if ~facts.Stop.GainIsGiven, text = text + ", the scatter of one run"; end
    elseif goals.Kind(rows) == "target"
        text = text + "no setting is closer to the target than " + best + " by more than " + amount;
        if ~facts.Stop.GainIsGiven, text = text + ", the scatter of one run"; end
    else
        text = text + best + " cannot be beaten by more than " + amount;
        if ~facts.Stop.GainIsGiven, text = text + ", the scatter of one run"; end
    end
    text = text + ".";
end

function text = limitsText(facts)
    text = "Best, the setting recommended now, keeps all limits with a chance of " + ...
        percent(facts.Best.LimitChance) + " for the average of many runs and " + ...
        percent(facts.Best.NewRunLimitChance) + " for one new run.";
end

function text = confirmedText(facts)
    text = "You can use the confirmed setting, " + facts.ConfirmedSetting + ". " + ...
        agreement(facts) + " This does not show that no better setting exists, or that this one " + ...
        "will hold on other days or with other raw material.";
end

function text = agreement(facts)
    measured = facts.Confirmation(facts.Confirmation.NumRuns > 0, :);
    number = max(measured.NumRuns);
    text = runsWord(number, "The confirmation run agrees", "The %d confirmation runs agree") + ...
        " with the model: " + comparisons(facts, measured) + ".";
end

function text = incompleteText(facts)
    % Some responses of the confirmation runs are still being measured.
    measured = facts.Confirmation(facts.Confirmation.NumRuns > 0, :);
    number = max(measured.NumRuns);
    text = "Add the missing results of " + ...
        listed(facts.Confirmation.Response(facts.Confirmation.NumRuns == 0).') + " for the " + ...
        runsWord(number, "confirmation run", "%d confirmation runs") + " first. So far " + ...
        pick(number, "it agrees", "they agree") + " with the model: " + ...
        comparisons(facts, measured) + ".";
end

function text = notConfirmedText(facts)
    measured = facts.Confirmation(facts.Confirmation.NumRuns > 0, :);
    number = max(measured.NumRuns);
    text = "Do not rely on the setting " + facts.ConfirmedSetting + ". ";
    if facts.Confirmed == "limit"
        text = text + runsWord(number, "The confirmation run agrees", "The %d confirmation runs agree") + ...
            " with the model, but " + brokenLimits(facts, measured) + ".";
        return
    end
    isOff = ~measured.Inside & ~isnan(measured.Lower);
    text = text + ...
        runsWord(number, "The confirmation run does", "The %d confirmation runs do") + ...
        " not agree with the model: " + comparisons(facts, measured(isOff, :)) + ". Check the " + ...
        "entries, and whether raw material, instrument or procedure has changed. If nothing has " + ...
        "changed, the model was wrong there.";
end

function text = comparisons(facts, rows)
    % "average Yield 84.0 %, expected 88.1 to 91.0 %"
    words = strings(1, height(rows));
    for j = 1:height(rows)
        k = find(facts.Names == rows.Response(j), 1);
        width = rows.Upper(j) - rows.Lower(j);
        words(j) = pick(rows.NumRuns(j), "", "average ") + rows.Response(j) + " " + ...
            patworks.doe.internal.valueText(rows.Mean(j), width, facts.Units(k));
        if ~isnan(width)
            words(j) = words(j) + ", expected " + patworks.doe.internal.valueText( ...
                [rows.Lower(j), rows.Upper(j)], width, facts.Units(k));
        end
    end
    text = strjoin(words, "; ");
end

function text = brokenLimits(facts, rows)
    words = strings(1, 0);
    for j = 1:height(rows)
        k = find(facts.Names == rows.Response(j), 1);
        limits = facts.Goals.Limits(k, :);
        broken = [rows.Mean(j) < limits(1), rows.Mean(j) > limits(2)];
        if ~any(broken), continue; end
        width = min([rows.Upper(j) - rows.Lower(j), 10*abs(rows.Mean(j) - limits(broken))]);
        words(end+1) = pick(rows.NumRuns(j), "", "average ") + rows.Response(j) + " is " + ...
            patworks.doe.internal.valueText(rows.Mean(j), width, facts.Units(k)) + ...
            " and the limit is " + ...
            patworks.doe.internal.valueText(limits(broken), NaN, facts.Units(k)); %#ok<AGROW> few
    end
    text = strjoin(words, "; ");
end

function text = valuesText(facts, values)
    words = strings(1, numel(values));
    for k = 1:numel(values)
        words(k) = facts.Names(k) + " " + ...
            patworks.doe.internal.valueText(values(k), facts.RunSD(k), facts.Units(k));
    end
    text = strjoin(words, ", ");
end

function answer = keepsGoingInSpite(facts)
    % The chance is high for the second time, but the numbers are not trusted.
    answer = facts.Status == "continue" && ~facts.IsTrusted && facts.Stop.GainIsGiven && ...
        facts.Stop.WhyNot == "" && facts.Stop.Chance >= 0.95 && facts.Stop.Previous >= 0.95;
end

function answer = isNotConfirmed(facts)
    answer = ismember(facts.Confirmed, ["differs", "limit"]);
end

function mask = hasGoal(goals)
    mask = ismember(goals.Kind, ["maximize", "minimize", "target"]);
end

function names = decisive(facts)
    % The responses that a search follows.
    names = facts.Names(hasGoal(facts.Goals));
    if isempty(names), names = facts.Names(facts.Goals.Limited); end
end

function text = makeThese(number, kind)
    text = "make this " + kind + "run";
    if number ~= 1, text = "make these " + number + " " + kind + "runs"; end
end

function text = runsWord(number, one, many)
    % ONE for a single run, else MANY with the number in place of %d.
    text = one;
    if number ~= 1, text = replace(many, "%d", string(number)); end
end

function text = pick(number, one, many)
    text = many;
    if number == 1, text = one; end
end

function text = capital(text)
    text = upper(extractBefore(text, 2)) + extractAfter(text, 1);
end

function text = spaced(text)
    if text ~= "", text = text + " "; end
end

function text = chanceWords(chance)
    if chance >= 0.995
        text = "a chance of more than 99 %";
    elseif chance < 0.01
        text = "a chance of less than 1 %";
    else
        whole = floor(100*chance + 1e-9);
        text = "a " + whole + " % chance";
        if ismember(whole, [8, 11, 18, 80:89]), text = "an " + whole + " % chance"; end
    end
end

function text = percent(chance)
    % Rounded down: 94.9 % is not yet 95 %.
    text = floor(100*chance + 1e-9) + " %";
    if chance >= 0.995, text = "more than 99 %"; end
    if chance < 0.01, text = "less than 1 %"; end
end

function text = listed(words, link)
    if nargin < 2, link = "and"; end
    text = strjoin(words, ", ");
    if numel(words) > 1
        text = strjoin(words(1:end-1), ", ") + " " + link + " " + words(end);
    end
end
