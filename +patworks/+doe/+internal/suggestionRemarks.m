function remarks = suggestionRemarks(facts)
    %suggestionRemarks - What else to say beside the advice
    %   REMARKS = suggestionRemarks(FACTS) returns a table with the variables
    %   Text and IsBefore, one row per remark that applies, the most important
    %   first. IsBefore is true for a remark that says how far the numbers can be
    %   trusted: suggestionText puts it before the advice.
    %
    %   FACTS is a scalar struct:
    %       Names, Units, Goals - of the responses, see suggestionText
    %       Results     - runs-by-responses, NaN without a usable result
    %       Waiting     - IDs of the runs that are waiting (column)
    %   and, when a setting could be recommended (Best not []):
    %       Best        - output of bestByChance, or []
    %       LimitChance - the chance that was asked for
    %       OutOfReach  - per response: constant and outside its limits
    %       Doubtful    - second output of modelCheck
    %       Ranges      - second output of rangeCheck
    %       Check       - first output of modelCheck
    %
    %   Order: a result that does not fit the others; ranges that were missed
    %   often; limits that no setting keeps; a model that predicts no better than
    %   the average for a response with a goal; then a second-order model that serves; a setting at the end
    %   of a range; results that span more than a factor of 20; waiting runs.
    %
    %   See also suggestionText, modelCheck, rangeCheck
    before = strings(0, 1);
    after = strings(0, 1);
    if ~isempty(facts.Best)
        before = [doubtfulResults(facts); missedRanges(facts); limitsNotKept(facts); poorModel(facts)];
        after = [secondOrderModel(facts); atTheEnd(facts)];
    end
    after = [after; largeSpan(facts); waitingRuns(facts)];
    remarks = table([before; after], [true(numel(before), 1); false(numel(after), 1)], ...
        VariableNames=["Text", "IsBefore"]);
end

function texts = doubtfulResults(facts)
    rows = facts.Doubtful;
    texts = strings(height(rows), 1);
    for j = 1:height(rows)
        unit = facts.Units(find(facts.Names == rows.Response(j), 1));
        width = rows.Upper(j) - rows.Lower(j);
        texts(j) = "Check the entry of run " + rows.RunID(j) + " first: " + rows.Response(j) + " " + ...
            patworks.doe.internal.valueText(rows.Value(j), width, unit) + ", expected " + ...
            patworks.doe.internal.valueText([rows.Lower(j), rows.Upper(j)], width, unit) + ...
            " from the other runs. If it is a typing error, correct it. If you know what went " + ...
            "wrong in the run, write withdrawn in State and the reason in Note. If you find no " + ...
            "fault, keep the result and repeat the run: it may be a real improvement.";
    end
end

function texts = missedRanges(facts)
    rows = facts.Ranges(facts.Ranges.TooSure, :);
    texts = strings(height(rows), 1);
    for j = 1:height(rows)
        texts(j) = "Do not rely on the chances given here. In " + rows.NumUnlike(j) + ...
            " of the last " + rows.NumRounds(j) + " rounds that can be judged " + ...
            rows.Response(j) + " came out unlike the prediction. Repeat an earlier run to see " + ...
            "whether the process has shifted, and check the entries of rounds " + ...
            listed(string(rows.Rounds{j})) + ".";
    end
end

function texts = limitsNotKept(facts)
    texts = strings(0, 1);
    lost = facts.Names(facts.OutOfReach);
    if ~isempty(lost)
        texts = "Do not confirm Best yet. All results of " + listed(lost) + " are equal and " + ...
            "outside the limits, so no setting can be expected to keep them. Check the " + ...
            "measurement and the limits.";
    elseif ~facts.Best.LimitsMet
        texts = "Do not confirm Best yet. No setting reaches a chance of " + ...
            floor(100*facts.LimitChance + 1e-9) + " % to keep all limits; Best is the most likely " + ...
            "one, with " + chanceShown(facts.Best.LimitChance) + ". If this stays low after more " + ...
            "rounds, check whether the limits can be met within these ranges.";
    end
end

function texts = poorModel(facts)
    % Only for the responses that the search follows: a response that is far
    % inside its limits may well be scatter and nothing else.
    texts = strings(0, 1);
    isPoor = facts.Check.R2(:).' < 0 & ismember(facts.Goals.Kind, ["maximize", "minimize", "target"]);
    if any(isPoor)
        texts = "Treat the predictions and chances as rough for now. The model predicts " + ...
            listed(facts.Names(isPoor)) + " of a run from the other runs no better than the " + ...
            "plain average does.";
    end
end

function texts = secondOrderModel(facts)
    texts = strings(0, 1);
    check = facts.Check;
    if ~all(check.QuadraticServes == "yes"), return; end
    k = find(ismember(facts.Goals.Kind, ["maximize", "minimize", "target"]), 1);
    if isempty(k), k = 1; end
    texts = "You can also work with a second-order model: fitResponseSurface, findBestSetting, " + ...
        "confirmRuns. It describes these runs well: predicting each run from the others, its " + ...
        "error is " + ...
        patworks.doe.internal.amountText(round(check.QuadraticError(k), 2, 'significant'), ...
        facts.Units(k), facts.Names(k)) + ", against " + ...
        patworks.doe.internal.amountText(round(check.Error(k), 2, 'significant'), "") + ...
        " for the model used here. It cannot show a second optimum.";
end

function texts = atTheEnd(facts)
    texts = strings(0, 1);
    names = facts.Best.AtBound;
    if isempty(names) || ~facts.Best.LimitsMet, return; end
    if isscalar(names)
        place = "Best lies at the lower end";
        if facts.Best.AtUpperBound, place = "Best lies at the upper end"; end
        texts = "Consider a wider range of " + names + ", if it is safe and the equipment allows " + ...
            "it. " + place + ", so better settings may lie beyond it.";
    else
        texts = "Consider wider ranges of " + listed(names) + ", if it is safe and the equipment " + ...
            "allows it. Best lies at an end of each, so better settings may lie beyond them.";
    end
end

function texts = largeSpan(facts)
    texts = strings(0, 1);
    for k = 1:numel(facts.Names)
        lowest = min(facts.Results(:, k));
        highest = max(facts.Results(:, k));
        if isempty(lowest) || ~(lowest > 0 && highest > 20*lowest), continue; end
        name = facts.Names(k);
        texts(end+1, 1) = "Use log10 of " + name + " instead of " + name + ": its largest result is " + ...
            round(highest/lowest) + " times its smallest. Convert the results, the limits and the " + ...
            "worthwhile gain, all of them."; %#ok<AGROW> one per response
    end
end

function texts = waitingRuns(facts)
    texts = strings(0, 1);
    number = numel(facts.Waiting);
    if number == 0, return; end
    if number == 1
        texts = facts.Waiting + " has no result and counts as waiting. If it will not be made, " + ...
            "write skipped in the column State.";
        return
    end
    words = listed(facts.Waiting);
    if number > 3, words = strjoin(facts.Waiting(1:2), ", ") + " and " + (number - 2) + " more runs"; end
    texts = words + " have no result and count as waiting. If they will not be made, write " + ...
        "skipped in the column State.";
end

function text = chanceShown(chance)
    text = floor(100*chance + 1e-9) + " %";
    if chance < 0.01, text = "less than 1 %"; end
end

function text = listed(words)
    words = reshape(words, 1, []);
    text = strjoin(words, ", ");
    if numel(words) > 1, text = strjoin(words(1:end-1), ", ") + " and " + words(end); end
end
