function reference = structuredReference()
    %structuredReference - Reference designs for whole plots and blocks in fixed shapes
    %   REFERENCE = doetest.structuredReference() decodes
    %   tests/fixtures/doe_structured_reference.json, written by
    %   make_doe_structured_fixture.py. The shapes jsondecode returns depend on
    %   the content (see doetest.exchangeReference), so the tests read the file
    %   through this function. Indices are 1-based, lists are columns. Fields:
    %     Enumerated - struct column, exhaustive optima: Name, Candidates (coded
    %       settings, one row per candidate, the first factor hard to change when
    %       WholePlot is given), Model ("linear" or "quadratic"), WholePlot and
    %       Block (one of them empty), BlockEffects, VarianceRatio, BestLogDet,
    %       BestI, OneD and OneI (one optimal selection for each criterion)
    %     Published - struct column, designs of Jones and Goos (2012): Name,
    %       WholePlot, Runs (coded settings), Values (one row per variance ratio:
    %       ratio, log det of the information matrix, average prediction variance)
    %     Sequences - struct column, searches on the three-level grid of
    %       NumFactors factors (first factor fastest, quadratic model): Name,
    %       NumFactors, NumHard (the leading factors), WholePlot and Block (empty
    %       when absent), BlockEffects, VarianceRatio, Criterion, Seed, Starts
    %       (struct column: HardGroup, Selected), Trace (start, phase, kind of
    %       move, whole plot or run, old, new, value, ridge), Selected (one final
    %       design per row) and Values (criterion of each start)
    folder = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'fixtures');
    data = jsondecode(fileread(fullfile(folder, 'doe_structured_reference.json')));

    list = entries(data.enumerated);
    enumerated = cell(numel(list), 1);
    for k = 1:numel(list)
        item = list{k};
        unit = columnOf(item.Unit);
        wholePlot = unit;
        block = zeros(0, 1);
        if string(item.Kind) == "block"
            wholePlot = zeros(0, 1);
            block = unit;
        end
        enumerated{k} = struct('Name', string(item.Name), ...
            'Candidates', double(item.Candidates), 'Model', string(item.Model), ...
            'WholePlot', wholePlot, 'Block', block, ...
            'BlockEffects', string(item.BlockEffects), ...
            'VarianceRatio', double(item.VarianceRatio), ...
            'BestLogDet', double(item.BestLogDet), 'BestI', double(item.BestI), ...
            'OneD', columnOf(item.OneD), 'OneI', columnOf(item.OneI));
    end

    list = entries(data.published);
    published = cell(numel(list), 1);
    for k = 1:numel(list)
        item = list{k};
        published{k} = struct('Name', string(item.Name), ...
            'WholePlot', columnOf(item.WholePlot), 'Runs', double(item.Runs), ...
            'Values', double(item.EtaLogDetI));
    end

    list = entries(data.sequences);
    sequences = cell(numel(list), 1);
    for k = 1:numel(list)
        item = list{k};
        given = entries(item.Starts);
        starts = struct('HardGroup', cell(numel(given), 1), 'Selected', cell(numel(given), 1));
        for s = 1:numel(given)
            starts(s).HardGroup = columnOf(given{s}.HardGroup);
            starts(s).Selected = columnOf(given{s}.Selected);
        end
        sequences{k} = struct('Name', string(item.Name), ...
            'NumFactors', double(item.NumFactors), 'NumHard', double(item.NumHard), ...
            'WholePlot', columnOf(item.WholePlot), 'Block', columnOf(item.Block), ...
            'BlockEffects', string(item.BlockEffects), ...
            'VarianceRatio', double(item.VarianceRatio), ...
            'Criterion', string(item.Criterion), 'Seed', double(item.Seed), ...
            'Starts', starts, 'Trace', reshape(double(item.Trace), [], 8), ...
            'Selected', reshape(double(item.Selected), numel(given), []), ...
            'Values', columnOf(item.Values));
    end

    reference = struct('Enumerated', vertcat(enumerated{:}), ...
        'Published', vertcat(published{:}), 'Sequences', vertcat(sequences{:}));
end
function list = entries(value)
    % Objects with equal keys decode to a struct array, others to a cell.
    if isstruct(value), list = num2cell(reshape(value, [], 1)); else, list = reshape(value, [], 1); end
end
function value = columnOf(value)
    value = reshape(double(value), [], 1);
end
