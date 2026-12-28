function [check, summary] = rangeCheck(plan, y, names, counted)
    %rangeCheck - Were the results of the added rounds like the predictions?
    %   CHECK = rangeCheck(PLAN, Y, NAMES, COUNTED) compares every round that
    %   patworks.doe.addRuns added with a model against what this model predicted
    %   for the round. PLAN has the field History of addRuns (without it CHECK
    %   has no rows). Y holds the results, one row per run of PLAN in standard
    %   order and one column per response, NaN where there is none, NAMES the
    %   names of the responses and COUNTED (logical, one per response) those with
    %   a goal or a limit.
    %
    %   CHECK is a table with one row per round and response:
    %       RoundNumber, Response
    %       NumRuns  - results that are compared: runs that were made at the
    %                  planned setting (plan.MadeRuns) and have a value
    %       Distance - squared distance of these results to the predictions, with
    %                  the covariance of the runs of the round; about NumRuns if
    %                  the model is right
    %       PValue   - chance of a distance at least as large if the model is
    %                  right; NaN without a result or a range
    %       Counts   - does this row count in SUMMARY? Not without PValue, not in
    %                  the first round that was added with a model (it then rests
    %                  on few runs, and the shift between days is unknown), and
    %                  not for a response outside COUNTED
    %       IsUnlike - PValue is below 0.05 divided by the number of responses in
    %                  COUNTED
    %
    %   [CHECK, SUMMARY] = rangeCheck(...) also returns a table with one row per
    %   response: Response, NumRounds (rounds that count, the last 6 at most),
    %   NumUnlike (how many of these are unlike the prediction), Rounds (cell
    %   with their numbers) and TooSure, true when NumUnlike is 3 or more: the
    %   ranges and chances of the model are then not to be trusted.
    %
    %   The runs of a round are judged together, because the runs of one day miss
    %   together when the day is shifted. A response is found by its name in the
    %   field ResponseNames of the question of the round, or by its place when
    %   that is missing.
    %
    %   See also modelCheck, patworks.doe.addRuns, patworks.doe.confirmRuns
    names = reshape(string(names), 1, []);
    counted = reshape(counted, 1, []);
    level = 0.05/max(nnz(counted), 1);
    history = [];
    if isfield(plan, 'History'), history = reshape(plan.History, 1, []); end
    if ~isempty(history)
        history = history(~cellfun(@isempty, {history.Predicted}));
    end
    numRows = numel(history)*numel(names);
    [roundNumber, numRuns] = deal(zeros(numRows, 1));
    response = strings(numRows, 1);
    [distance, pValue] = deal(NaN(numRows, 1));
    [counts, isUnlike] = deal(false(numRows, 1));
    row = 0;
    for h = 1:numel(history)
        entry = history(h);
        [found, place] = ismember(string(entry.RunIDs), string(plan.RunIDs));
        asPlanned = false(numel(found), 1);
        asPlanned(found) = isAsPlanned(plan, entry.PlannedRuns(found, :), place(found));
        for k = 1:numel(names)
            row = row + 1;
            roundNumber(row) = entry.RoundNumber;
            response(row) = names(k);
            column = k;
            if isstruct(entry.Question) && isfield(entry.Question, 'ResponseNames')
                column = find(string(entry.Question.ResponseNames) == names(k), 1);
            end
            if isempty(column) || column > size(entry.Predicted, 2), continue; end
            results = NaN(numel(found), 1);
            results(found) = y(place(found), k);
            used = asPlanned & ~isnan(results);
            numRuns(row) = nnz(used);
            covariance = entry.Covariance(used, used, column);
            if ~any(used) || any(isnan(covariance), 'all'), continue; end
            apart = results(used) - entry.Predicted(used, column);
            distance(row) = apart.'*(covariance\apart);
            pValue(row) = gammainc(distance(row)/2, numRuns(row)/2, 'upper');
            counts(row) = h > 1 && counted(k);
            isUnlike(row) = pValue(row) < level;
        end
    end
    check = table(roundNumber, response, numRuns, distance, pValue, counts, isUnlike, ...
        VariableNames=["RoundNumber", "Response", "NumRuns", "Distance", "PValue", ...
        "Counts", "IsUnlike"]);

    [numRounds, numUnlike] = deal(zeros(numel(names), 1));
    rounds = cell(numel(names), 1);
    for k = 1:numel(names)
        rows = find(counts & response == names(k));
        rows = rows(max(numel(rows) - 5, 1):end);
        numRounds(k) = numel(rows);
        rounds{k} = reshape(roundNumber(rows(isUnlike(rows))), 1, []);
        numUnlike(k) = numel(rounds{k});
    end
    summary = table(names.', numRounds, numUnlike, rounds, numUnlike >= 3, ...
        VariableNames=["Response", "NumRounds", "NumUnlike", "Rounds", "TooSure"]);
end

function same = isAsPlanned(plan, planned, rows)
    % Was the run made at the planned setting? Within 1e-6 of the range, the
    % limit of joinResults; without MadeRuns every run was.
    same = true(numel(rows), 1);
    if ~isfield(plan, 'MadeRuns') || isempty(rows), return; end
    made = plan.MadeRuns(rows, :);
    schema = plan.Schema;
    for k = 1:numel(schema.Names)
        name = schema.Names(k);
        if schema.Types(k) == "categorical"
            same = same & string(made.(name)) == string(planned.(name));
        else
            same = same & abs(made.(name) - planned.(name)) <= 1e-6*diff(schema.Bounds(k, :));
        end
    end
end
