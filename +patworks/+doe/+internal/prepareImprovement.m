function task = prepareImprovement(fits, goals, unit, labels, numDraws)
    %prepareImprovement - Everything that scoring a possible next run needs once
    %   TASK = prepareImprovement(FITS, GOALS, UNIT, LABELS, NUMDRAWS) draws the
    %   true responses NUMDRAWS times (a multiple of 16) at all runs, with the
    %   coordinates UNIT and LABELS (see processCoordinates): made, waiting and
    %   failed ones, and those already chosen for this batch. No setting may be
    %   listed twice. FITS is the struct array with the fit of every response and
    %   GOALS the output of processGoals. scoreImprovement takes TASK.
    %
    %   TASK is a scalar struct:
    %       IsClosed  - true for one response to maximize or minimize without
    %                   limits that count: noisyImprovement is then exact
    %       Drawn     - cell with one output of conditionOnDraws per response, []
    %                   for a response without a goal or limit
    %       Normals   - draws-by-responses: one more fixed number per draw, for
    %                   the response at the new setting
    %       Goals     - GOALS, with Floor set when there are limits: the smallest
    %                   goalValue drawn at the runs less 0.2*GOALS.Scale
    %       Reference - 1-by-draws: largest score at the runs in every draw
    %       CutsAtZero - true when a score below zero means a broken limit
    %
    %   The same input gives the same numbers, also in the next run of the batch,
    %   when UNIT and LABELS have one more row at the end. Every response has its
    %   own seed.
    %
    %   See also scoreImprovement, searchRuns, conditionOnDraws
    numResponses = numel(fits);
    isUsed = goals.Kind ~= "none";
    counts = goals.Limited & ~[fits.IsConstant];
    isClosed = goals.Main > 0 && ~any(counts);
    if isClosed
        isClosed = goals.Kind(goals.Main) ~= "target" && ~fits(goals.Main).IsConstant;
    end
    if isClosed, isUsed = (1:numResponses) == goals.Main; end
    drawn = cell(1, numResponses);
    values = cell(1, numResponses);
    normals = zeros(numDraws, numResponses);
    for k = 1:numResponses
        values{k} = zeros(numDraws, size(unit, 1));
        if ~isUsed(k), continue; end
        drawn{k} = patworks.doe.internal.conditionOnDraws( ...
            fits(k), unit, labels, numDraws, k, isClosed);
        values{k} = drawn{k}.Values;
        normals(:, k) = patworks.doe.internal.fixedNormals(numDraws, 1, 1000 + k);
    end
    if goals.Main > 0 && any(counts)
        best = patworks.doe.internal.goalValue(goals, goals.Main, values{goals.Main});
        goals.Floor = min(best, [], 'all') - 0.2*goals.Scale;
    end
    reference = max(patworks.doe.internal.scoreOfDraws(goals, values), [], 2).';
    task = struct('IsClosed', isClosed, 'Drawn', {drawn}, 'Normals', normals, ...
        'Goals', goals, 'Reference', reference, ...
        'CutsAtZero', goals.HasGoal && (goals.Main == 0 || any(counts)));
end
