function reference = mixedReference()
    %mixedReference - Mixed-model reference fixture in fixed shapes
    %   REFERENCE = doetest.mixedReference() decodes
    %   tests/fixtures/doe_mixed_reference.json. The shapes jsondecode returns
    %   depend on the content (a list of one is a scalar, an empty list or null
    %   is [], objects with unequal keys are a cell), so the tests read the
    %   fixture through this function. REFERENCE is a struct column with one
    %   element per data set, for the coded model matrix X (runs by terms):
    %     Name, Model  - Model is "custom" when X is not a polynomial in Runs
    %     Runs         - coded settings (none for "custom"), X, Y
    %     Groups       - labels of the random factors, one column each, the
    %                    outermost first
    %     FixedBlocks  - labels of the fixed blocks (no rows without them)
    %     Components, ComponentDF, AtZero - rows; the run-to-run variance is
    %                    last and has no element in AtZero
    %     Coefficients, StandardErrorGLS (without the Kenward-Roger
    %                    correction), StandardError, DF - columns
    %     Points       - no elements, or a struct with Runs, Prediction, MeanSE,
    %                    MeanDF, NewRunSE and NewRunDF
    %     Tests        - struct column: Rows (coefficients tested together), F,
    %                    DFNum, DFDen, Scale
    folder = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'fixtures');
    raw = jsondecode(fileread(fullfile(folder, 'doe_mixed_reference.json')));
    items = raw.cases;
    if isstruct(items), items = num2cell(items); end
    cases = cell(numel(items), 1);
    for k = 1:numel(items)
        item = items{k};
        numRuns = size(item.X, 1);
        components = reshape(double(item.Components), 1, []);
        groups = double(item.Groups);
        if numel(components) == 2
            groups = reshape(groups, numRuns, 1);
        else
            groups = groups.';
        end
        points = struct([]);
        if isfield(item, 'Points')
            point = item.Points;
            points = struct('Runs', double(point.Runs), 'Prediction', column(point.Prediction), ...
                'MeanSE', column(point.MeanSE), 'MeanDF', column(point.MeanDF), ...
                'NewRunSE', column(point.NewRunSE), 'NewRunDF', column(point.NewRunDF));
        end
        tests = struct('Rows', {}, 'F', {}, 'DFNum', {}, 'DFDen', {}, 'Scale', {});
        for t = 1:numel(item.Tests)
            entry = item.Tests(t);
            tests(t, 1) = struct('Rows', reshape(double(entry.Rows), 1, []), ...
                'F', double(entry.F), 'DFNum', double(entry.DFNum), ...
                'DFDen', double(entry.DFDen), 'Scale', double(entry.Scale));
        end
        cases{k} = struct('Name', string(item.Name), 'Model', string(item.Model), ...
            'Runs', double(item.Runs), 'X', double(item.X), 'Y', column(item.Y), ...
            'Groups', groups, 'FixedBlocks', column(item.FixedBlocks), ...
            'Components', components, 'ComponentDF', column(item.ComponentDF).', ...
            'AtZero', logical(column(item.AtZero).'), ...
            'Coefficients', column(item.Coefficients), ...
            'StandardErrorGLS', column(item.StandardErrorGLS), ...
            'StandardError', column(item.StandardError), 'DF', column(item.DF), ...
            'Points', points, 'Tests', tests);
    end
    reference = vertcat(cases{:});
end

function values = column(values)
    values = reshape(double(values), [], 1);
end
