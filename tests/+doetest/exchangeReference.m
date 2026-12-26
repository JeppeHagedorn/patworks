function reference = exchangeReference()
    %exchangeReference - Reference values of the exchange search in fixed shapes
    %   REFERENCE = doetest.exchangeReference() decodes
    %   tests/fixtures/doe_optimal_reference.json (exhaustive optima) and
    %   tests/fixtures/doe_exchange_reference.json (exchange sequences and
    %   starts). The shapes jsondecode returns depend on the content (a list of
    %   one is a scalar, an empty list or null is [], objects with unequal keys
    %   are a cell), so the engine tests read both through this function.
    %   Indices are 1-based. Fields:
    %     Optima - struct column: Name, C, F, B, NumRuns, AvoidDuplicates,
    %       MomentRank, BestLogDet, BestI (NaN when not referenced), OptimalD
    %       and OptimalI (one optimal selection per row; no rows when there are
    %       too many to list)
    %     ClosedForms - the closed forms of the first fixture, as decoded
    %     Sequences - struct column: Name, Criterion, C, F, B, NumRuns,
    %       AvoidDuplicates, MaxPasses, Selected, BestStart, RidgeStarts,
    %       FailedStarts, CandidateCondition, StartIndices (one start per row)
    %       and Starts, a struct column: Exchanges (phase, position, candidate
    %       removed, candidate added), Values, RidgePhase, UsedRidge, Final,
    %       Status, Criterion, Passes
    %     SeedStarts - struct column: Seed, NumCandidates, NumRuns,
    %       AvoidDuplicates, Starts (one start per row)
    %     UniformCheck - struct: Seed, First (row of doubles)
    folder = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'fixtures');
    optimal = jsondecode(fileread(fullfile(folder, 'doe_optimal_reference.json')));
    exchange = jsondecode(fileread(fullfile(folder, 'doe_exchange_reference.json')));

    items = entries(optimal.cases);
    optima = cell(numel(items), 1);
    for k = 1:numel(items)
        item = items{k};
        numTerms = size(item.C, 2);
        numRuns = double(item.n);
        bestI = double(item.BestI);
        if isempty(bestI), bestI = NaN; end
        optima{k} = struct('Name', string(item.Name), 'C', double(item.C), ...
            'F', rowsOf(item.F, numTerms), 'B', double(item.B), 'NumRuns', numRuns, ...
            'AvoidDuplicates', logical(item.AvoidDuplicates), ...
            'MomentRank', double(item.MomentRank), ...
            'BestLogDet', double(item.BestLogDet), 'BestI', bestI, ...
            'OptimalD', optionalRows(item, 'OptimalD', numRuns), ...
            'OptimalI', optionalRows(item, 'OptimalI', numRuns));
    end

    items = entries(exchange.Cases);
    sequences = cell(numel(items), 1);
    for k = 1:numel(items)
        item = items{k};
        numTerms = size(item.C, 2);
        numRuns = double(item.n);
        rawStarts = entries(item.Starts);
        starts = cell(numel(rawStarts), 1);
        indices = zeros(numel(rawStarts), numRuns);
        for s = 1:numel(rawStarts)
            raw = rawStarts{s};
            criterion = double(raw.Criterion);
            if isempty(criterion), criterion = NaN; end
            indices(s, :) = double(raw.Start);
            starts{s} = struct('Exchanges', rowsOf(raw.Exchanges, 4), ...
                'Values', rowsOf(raw.Values, 1), 'RidgePhase', rowsOf(raw.RidgePhase, 1), ...
                'UsedRidge', logical(raw.UsedRidge), 'Final', rowsOf(raw.Final, 1), ...
                'Status', string(raw.Status), 'Criterion', criterion, ...
                'Passes', double(raw.Passes));
        end
        sequences{k} = struct('Name', string(item.Name), 'Criterion', string(item.Criterion), ...
            'C', double(item.C), 'F', rowsOf(item.F, numTerms), 'B', double(item.B), ...
            'NumRuns', numRuns, 'AvoidDuplicates', logical(item.AvoidDuplicates), ...
            'MaxPasses', double(item.MaxPasses), 'Selected', rowsOf(item.Selected, 1), ...
            'BestStart', double(item.BestStart), 'RidgeStarts', double(item.RidgeStarts), ...
            'FailedStarts', double(item.FailedStarts), ...
            'CandidateCondition', double(item.CandidateCondition), ...
            'StartIndices', indices, 'Starts', vertcat(starts{:}));
    end

    items = entries(exchange.SeedStarts);
    seedStarts = cell(numel(items), 1);
    for k = 1:numel(items)
        item = items{k};
        numRuns = double(item.n);
        seedStarts{k} = struct('Seed', double(item.Seed), ...
            'NumCandidates', double(item.NumCandidates), 'NumRuns', numRuns, ...
            'AvoidDuplicates', logical(item.AvoidDuplicates), ...
            'Starts', rowsOf(item.Starts, numRuns));
    end

    reference = struct('Optima', vertcat(optima{:}), 'ClosedForms', optimal.closedForms, ...
        'Sequences', vertcat(sequences{:}), 'SeedStarts', vertcat(seedStarts{:}), ...
        'UniformCheck', struct('Seed', double(exchange.UniformCheck.Seed), ...
        'First', reshape(double(exchange.UniformCheck.First), 1, [])));
end
function list = entries(value)
    % Objects with equal keys decode to a struct array, others to a cell.
    if isstruct(value), list = num2cell(reshape(value, [], 1)); else, list = reshape(value, [], 1); end
end
function rows = rowsOf(value, numColumns)
    % A list of rows (or a list of numbers, NUMCOLUMNS 1), also when empty.
    rows = reshape(double(value), [], numColumns);
end
function rows = optionalRows(item, name, numColumns)
    rows = zeros(0, numColumns);
    if isfield(item, name), rows = rowsOf(item.(name), numColumns); end
end
