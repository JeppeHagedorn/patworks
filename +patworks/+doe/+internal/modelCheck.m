function [check, doubtful] = modelCheck(model, runIDs)
    %modelCheck - How well the smooth and a second-order model predict the runs
    %   CHECK = modelCheck(MODEL, RUNIDS) judges a fitted GaussianProcessModel by
    %   the runs it was fitted to, each predicted from the others. RUNIDS holds
    %   one text per run of MODEL. CHECK is a table with one row per response:
    %       Response, NumRuns   - name, and number of results
    %       RunSD, BlockSD      - scatter of one run and of the shifts between
    %                             blocks, see GaussianProcessModel
    %       Error, R2           - of the smooth model, see its LeaveOneOut
    %       QuadraticError, QuadraticR2 - the same for a full second-order model
    %                             with the same scatter and shifts
    %       QuadraticRunsNeeded - number of its terms plus 5
    %       QuadraticServes     - "cannot judge" with fewer results than that,
    %                             when a term depends on a single run, or for a
    %                             response that never changed; "yes" when
    %                             QuadraticR2 is above 0.9 and QuadraticError is
    %                             not above Error; else "no", which is weak
    %                             evidence with noisy runs
    %       LargestResidualRun  - run that fits worst to the others ("" if none)
    %       LargestResidual     - its error in standard deviations
    %
    %   [CHECK, DOUBTFUL] = modelCheck(...) also returns a table of the runs that
    %   may be wrong: per response the one with the largest error, if that is
    %   above 3. It has the variables Response, RunRow (row of the run in MODEL),
    %   RunID, Value (its result), and Lower and Upper: where 95 % of such
    %   results would lie by the other runs. Nothing is left out of the model.
    %
    %   See also patworks.doe.GaussianProcessModel, leaveOneOut, rangeCheck
    names = reshape(model.ResponseNames, [], 1);
    number = numel(names);
    runIDs = reshape(string(runIDs), [], 1);
    quadratic = model.secondOrderCheck();
    needed = quadratic.NumTerms + 5;
    left = model.LeaveOneOut;
    isConstant = [model.Processes.IsConstant];
    serves = repmat("no", number, 1);
    serves(quadratic.R2 > 0.9 & quadratic.Error <= left.Error) = "yes";
    serves(quadratic.NumRuns < needed | ~quadratic.AllDefined | isConstant) = "cannot judge";

    worstRun = strings(number, 1);
    largest = NaN(number, 1);
    rows = zeros(number, 1);
    for k = find(~isConstant)
        [worst, row] = max(abs(left.Standardized(:, k)));       % NaN without a result
        if isnan(worst), continue; end
        rows(k) = row;
        worstRun(k) = runIDs(row);
        largest(k) = left.Standardized(row, k);
    end
    check = table(names, quadratic.NumRuns.', model.RunSD.', model.BlockSD.', left.Error.', ...
        left.R2.', quadratic.Error.', quadratic.R2.', repmat(needed, number, 1), serves, ...
        worstRun, largest, VariableNames=["Response", "NumRuns", "RunSD", "BlockSD", "Error", ...
        "R2", "QuadraticError", "QuadraticR2", "QuadraticRunsNeeded", "QuadraticServes", ...
        "LargestResidualRun", "LargestResidual"]);

    found = reshape(find(abs(largest) > 3), [], 1);
    [value, lower, upper] = deal(zeros(numel(found), 1));
    for j = 1:numel(found)
        k = found(j);
        row = rows(k);
        value(j) = model.Y(row, k);
        expected = value(j) - left.Residuals(row, k);
        spread = 1.959963984540054*left.Residuals(row, k)/largest(k);
        lower(j) = expected - spread;
        upper(j) = expected + spread;
    end
    doubtful = table(names(found), rows(found), worstRun(found), value, lower, upper, ...
        VariableNames=["Response", "RunRow", "RunID", "Value", "Lower", "Upper"]);
end
