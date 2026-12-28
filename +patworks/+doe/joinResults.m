function [results, info, plan] = joinResults(plan, source, options)
    %joinResults - Read measured results back and match them to the runs by run ID
    %   RESULTS = patworks.doe.joinResults(PLAN, FILE) reads a filled run
    %   sheet (exportPlan with one column added per result) and returns the
    %   results in the standard order of PLAN.PhysicalRuns, ready for
    %   fitResponseSurface. RESULTS = joinResults(PLAN, T) does the same for a
    %   table. Rows are matched by RunID, so they may be in any order, and
    %   runs that are not measured yet may be empty or left out.
    %
    %   [RESULTS, INFO] = patworks.doe.joinResults(...) also reports what is
    %   missing and what differs from the plan.
    %
    %   [RESULTS, INFO, PLAN] = patworks.doe.joinResults(...) also returns the
    %   plan with what the sheets say about the runs: their states and the
    %   settings that were really used. suggestRuns needs this plan.
    %
    %   RESULTS = patworks.doe.joinResults(PLAN, [FILE1, FILE2, ...]) reads the
    %   sheets of several rounds together. To mix files and tables, list them
    %   in a cell array.
    %
    %   Inputs:
    %       PLAN      - struct from patworks.doe.design or patworks.doe.addRuns
    %       FILE or T - .csv, .txt, .tsv, .xlsx, .xlsm or .xls file (first
    %                   sheet), or a table. One row holds the column names,
    %                   with a column RunID, and one row follows per run.
    %
    %   Options:
    %       ResponseNames - columns with results (default []: every column
    %                       that is not a factor or a run sheet column)
    %       Conflicts     - when two sources differ for one run: "error"
    %                       (default), or "last" to take the later source. With
    %                       "last" a new file can correct an older one
    %
    %   Result:
    %       RESULTS - table with RunID and one numeric column per result, one
    %                 row per planned run in standard order; NaN where nothing
    %                 is measured
    %       INFO    - struct: ResponseNames, NumMeasured (runs with a value,
    %                 per result), MissingRunIDs (runs without any value),
    %                 ChangedSettings (runs that were made at another setting
    %                 than the planned one, by more than 1e-6 of the factor
    %                 range, according to their factor cells), DecimalMark
    %                 ("point", "comma", "mixed" or "unknown"; one per source),
    %                 Notes (text of the column Note, one per planned run)
    %       PLAN    - the plan with two fields, one row per run:
    %                 RunStates "made" (it has a result), "failed", "withdrawn",
    %                           "skipped" or "" (waiting for its results)
    %                 MadeRuns  the settings that were really used; the planned
    %                           ones where the sources give nothing else
    %
    %   Notes:
    %       Results must be numbers. An empty cell or NaN means not measured.
    %       Any other text, such as "<0.05", "n/a", "12 %" or a date, is an
    %       error that names the run and the column; nothing is guessed. In every
    %       column the words NaN, NaT and <undefined> count as empty, because
    %       readtable and writetable turn empty cells into them.
    %
    %       A column State says why a run has no result, or that its result
    %       must not be used. Leave it empty for a run that is still to be made
    %       or that went well. Capitals make no difference:
    %       failed    - the run was made, but nothing usable came out
    %       withdrawn - there is a result, but it is known to be wrong
    %       skipped   - the run was not made and will not be, or its result was
    %                   lost for a reason that has nothing to do with the setting
    %       The results of such a run are NaN, also when numbers are there. A
    %       state in the plan stays until a source with a column State names the
    %       run. "made" is what the plan notes for a run with a result. In a
    %       sheet it counts only beside a result. State, Note, RoundNumber and
    %       the other run sheet columns are never read as results.
    %
    %       With several sources every one needs the column RunID and is read by
    %       itself, with its own decision on commas. An empty cell never
    %       contradicts anything. Different results, states or settings for one
    %       run are the error patworks:doe:ResultsConflict; see Conflicts. Give
    %       all sheets every time: a run that had a result before and has none
    %       now gives the warning patworks:doe:ResultsMissing.
    %
    %       A comma can be a decimal mark or a thousands separator. One
    %       decision holds for the whole source. "85,3" can only be a decimal
    %       comma and "85.3" only a decimal point; such cells settle how
    %       "1,234" and "1.234" are read. If no result settles it, the factor
    %       cells can, because their planned values are known, and a file
    %       separated by semicolons is taken to have decimal commas. With no
    %       sign at all "1.234" is 1.234, and "1,234" is refused with both
    %       readings named. An unclear number is also refused when the signs
    %       speak for the other mark, or for both.
    %       This is stricter than patworks.io.readTable, whose rule is made
    %       for axis values.
    %
    %       Between commas, a number with a decimal comma needs quotes, as
    %       spreadsheets write it. A row where a number may have been split in
    %       two is an error if it has more or fewer cells than there are
    %       columns. This includes a number at the end of a remark in the
    %       column Note. A split number that fills the row exactly cannot be told
    %       from two results; with decimal commas, use quotes or semicolons
    %       between the columns.
    %
    %       Give the file rather than a table from readtable, which has already
    %       decided what the commas mean. Cells that a workbook stores as
    %       numbers are taken as they are; a cell formatted as a percentage
    %       holds 0.853 where it shows 85.3 %.
    %
    %       If a run was made at another setting, write that setting into its
    %       factor cells. The difference gives the warning
    %       patworks:doe:SettingsDiffer. PLAN.PhysicalRuns keeps the planned
    %       settings and PLAN.MadeRuns gets the ones that were used; give
    %       MadeRuns to fitResponseSurface for a fit on them. With the third
    %       output, a factor cell that is no number, or no label of the factor,
    %       is an error.
    %
    %       A run sheet of all rounds also lists runs whose results are in an
    %       older sheet. A factor cell that only repeats the planned setting, or
    %       the one in PLAN.MadeRuns, therefore counts only in a row with a
    %       result or with the state failed, withdrawn or skipped. When such a
    %       row gives the planned setting for a run that was known to be made at
    %       another one, the warning patworks:doe:SettingsDiffer names the run.
    %
    %   Example:
    %       factors = patworks.doe.FactorSchema(["Temperature","pH"], Bounds=[20 80; 4 8]);
    %       plan = patworks.doe.design(factors, Seed=42);
    %       sheet = patworks.doe.planRunSheet(plan);
    %       sheet.Yield = ["85,3"; "78"; ""; "91,2"];     % typed with decimal commas
    %       file = string(tempname) + ".csv";
    %       writetable(sheet, file, Delimiter=";");
    %       [results, info] = patworks.doe.joinResults(plan, file)
    %       delete(file);
    %
    %   See also exportPlan, planRunSheet, addRuns, joinSpectra, fitResponseSurface
    arguments
        plan (1,1) struct
        source
        options.ResponseNames = []
        options.Conflicts {mustBeTextScalar, mustBeMember(options.Conflicts, ["error", "last"])} = "error"
    end
    planned = reshape(string(plan.RunIDs), [], 1);
    if numel(unique(planned)) ~= numel(planned)
        error('patworks:doe:RunIdentity','Planned run IDs must be unique.');
    end
    [sources, labels] = sourceList(source);
    count = numel(sources);
    sheets = cell(1, count);
    candidates = strings(1, 0);
    for s = 1:count
        sheets{s} = inSource(@() checkedSheet(readSheet(sources{s})), labels(s), count);
        names = sheets{s}.Names;
        candidates = [candidates, names(isResultColumn(names, plan.Schema))]; %#ok<AGROW>
    end
    [responses, automatic] = responseColumns(options.ResponseNames, unique(candidates, 'stable'));

    % Every source is read by itself; then each fills what the ones before left
    % open. COLLECTED holds one matrix with a row per run for the results, the
    % settings (labels as their numbers) and the states (as numbers).
    numRuns = numel(planned);
    factors = plan.Schema.Names;
    collected = struct('Results', emptyPart(numRuns, numel(responses)), ...
        'Settings', emptyPart(numRuns, numel(factors)), 'States', emptyPart(numRuns, 1));
    changed = false(numRuns, numel(factors));        % as far as the sources say now
    elsewhere = madeElsewhere(plan);                 % made at another setting, once known
    unread = strings(numRuns, numel(factors));       % factor cells that are no setting
    hasStates = false(numRuns, 1);                   % runs of a source with a column State
    notes = strings(numRuns, 1);
    marks = strings(1, count);
    for s = 1:count
        part = inSource(@() readPart(sheets{s}, plan, planned, responses, automatic), ...
            labels(s), count);
        for kind = ["Results", "Settings", "States"]
            [collected.(kind), clash] = overlay(collected.(kind), part.(kind), part.Run, s);
            if ~isempty(clash) && options.Conflicts == "error"
                raiseConflict(clash, kind, planned(part.Run(clash.Row)), responses, plan.Schema, ...
                    labels(clash.Source), labels(s));
            end
        end
        given = part.Settings.Given;
        unread(part.Run, :) = replaced(unread(part.Run, :), part.Unread, given);
        isOpen = collected.Settings.Source(part.Run, :) == 0;    % no source has settled it
        changed(part.Run, :) = replaced(changed(part.Run, :), part.Changed, ...
            given | part.Changed & isOpen);
        elsewhere = elsewhere | changed;
        hasStates(part.Run) = hasStates(part.Run) | part.HasStates;
        notes(part.Run) = bothNotes(notes(part.Run), part.Notes);
        marks(s) = part.Mark;
    end

    [states, lost] = runStates(plan, collected.States.Value, hasStates, collected.Results.Value);
    measured = collected.Results.Value;
    measured(ismember(states, ["failed", "withdrawn", "skipped"]), :) = NaN;
    results = [table(planned, VariableNames="RunID"), ...
        array2table(measured, VariableNames=responses)];
    info = struct('ResponseNames', responses, 'NumMeasured', sum(~isnan(measured), 1), ...
        'MissingRunIDs', planned(all(isnan(measured), 2)), ...
        'ChangedSettings', planned(any(changed, 2)), 'DecimalMark', marks, 'Notes', notes);
    if nargout > 2
        plan.RunStates = states;
        plan.MadeRuns = madeRuns(plan, planned, collected.Settings, unread);
    end
    if any(changed, 'all')
        warning('patworks:doe:SettingsDiffer', ...
            ['The settings of %s differ from the plan. PhysicalRuns keeps the planned settings; ' ...
            'the plan in the third output of joinResults has the settings used, in MadeRuns.'], ...
            shortList(info.ChangedSettings));
    end
    isBack = any(elsewhere & ~changed & collected.Settings.Source > 0, 2);
    if any(isBack)
        warning('patworks:doe:SettingsDiffer', ...
            ['%s was known to be made at another setting, but the last source gives the planned ' ...
            'one, which counts now. If that is wrong, correct the factor cells of the run.'], ...
            shortList(planned(isBack)));
    end
    if any(lost)
        warning('patworks:doe:ResultsMissing', ...
            ['%s had a result before and has none now. Give the sheets of all rounds; to give ' ...
            'up a result write withdrawn into the column State.'], shortList(planned(lost)));
    end
end

function [sources, labels] = sourceList(source)
    % The sources as a cell row, and what to call each in a message.
    sources = {source};
    if iscell(source)
        sources = reshape(source, 1, []);
    elseif isstring(source) && ~isscalar(source)
        sources = reshape(num2cell(source), 1, []);
    end
    if isempty(sources)
        error('patworks:doe:ResultsFile','Supply a file name or a table with the results.');
    end
    labels = "source " + (1:numel(sources));
    for k = 1:numel(sources)
        item = sources{k};
        if (ischar(item) && isrow(item) || isstring(item) && isscalar(item)) && ~ismissing(string(item))
            labels(k) = string(item);
        end
    end
end

function value = inSource(action, label, count)
    % Run ACTION; with several sources an error says which one it is about.
    if count == 1
        value = action();
        return
    end
    try
        value = action();
    catch problem
        if ~startsWith(string(problem.identifier), "patworks:"), rethrow(problem); end
        throw(MException(problem.identifier, '%s: %s', label, problem.message));
    end
end

function mask = isResultColumn(names, schema)
    % A factor of an older plan may have the name of a run sheet column.
    mask = ~ismember(names, schema.Names) & ...
        ~ismember(names, patworks.doe.internal.sheetColumns());
end

function part = readPart(sheet, plan, planned, responses, automatic)
    % What one source says about its runs (rows Run of the plan).
    names = sheet.Names;
    isResult = isResultColumn(names, plan.Schema);
    [ids, run] = matchedRuns(sheet, planned);
    [settings, pointSeen, commaSeen] = compareSettings(sheet, plan, run, ...
        find(ismember(names, plan.Schema.Names)));
    isNote = isColumn(names, "Note", plan.Schema);
    isSurprise = any(settings.Changed & ~settings.Repeats, 2);
    checkShortRows(sheet, ids, isSurprise, find(isResult | isNote), isNote);

    [present, columns] = ismember(responses, names);
    [values, mark] = readValues(sheet, columns(present), ids, pointSeen, commaSeen, automatic);
    results = NaN(numel(run), numel(responses));
    results(:, present) = values;
    [used, unread] = usedSettings(settings, mark);
    ranges = diff(plan.Schema.Bounds, 1, 2).';
    ranges(plan.Schema.Types == "categorical") = 0;
    [states, hasStates] = readStates(sheet, ids, isColumn(names, "State", plan.Schema));

    % planRunSheet fills in "made" and the settings of a run. In a sheet of all
    % rounds they say nothing new about a run whose result is in another sheet.
    hasResult = any(~isnan(results), 2);
    states(states == 1 & ~hasResult) = NaN;
    speaks = settings.Given & (~settings.Repeats | hasResult | states > 1);
    part = struct('Run', run, ...
        'Results', givenPart(results, ~isnan(results), 1e-12*abs(results)), ...
        'Settings', givenPart(used, speaks, 1e-6*ranges), ...
        'States', givenPart(states, ~isnan(states), 0), ...
        'Changed', settings.Changed, 'Unread', unread, 'HasStates', hasStates, ...
        'Notes', cellTexts(sheet, isNote), 'Mark', mark);
end

function mask = isColumn(names, name, schema)
    mask = names == name & ~any(schema.Names == name);
end

function part = emptyPart(numRuns, width)
    part = struct('Value', NaN(numRuns, width), 'Source', zeros(numRuns, width));
end

function part = givenPart(value, given, tolerance)
    part = struct('Value', value, 'Given', given, 'Tolerance', tolerance);
end

function [part, clash] = overlay(part, new, run, source)
    % Put the given cells of NEW over PART. CLASH describes the first one that
    % contradicts an earlier source, [] if none does.
    value = part.Value(run, :);
    from = part.Source(run, :);
    same = abs(value - new.Value) <= new.Tolerance | isnan(value) & isnan(new.Value);
    [column, row] = find((new.Given & from > 0 & ~same).', 1);
    clash = [];
    if ~isempty(row)
        clash = struct('Row', row, 'Column', column, 'Old', value(row, column), ...
            'New', new.Value(row, column), 'Source', from(row, column));
    end
    part.Value(run, :) = replaced(value, new.Value, new.Given);
    from(new.Given) = source;
    part.Source(run, :) = from;
end

function old = replaced(old, new, given)
    old(given) = new(given);
end

function raiseConflict(clash, kind, run, responses, schema, before, now)
    words = [cellText(clash.Old, kind, clash.Column, schema), cellText(clash.New, kind, clash.Column, schema)];
    name = "State";
    if kind == "Results"
        name = responses(clash.Column);
    elseif kind == "Settings"
        name = schema.Names(clash.Column);
    end
    error('patworks:doe:ResultsConflict', ...
        ['Run %s, %s: %s in %s, but %s in %s. Correct one of them, or give Conflicts="last" to ' ...
        'take the later source.'], run, name, words(1), before, words(2), now);
end

function text = cellText(value, kind, column, schema)
    if isnan(value)
        text = "text that is no setting";
    elseif kind == "States"
        text = stateWords(value);
    elseif kind == "Settings" && schema.Types(column) == "categorical"
        text = string(schema.Levels{column}(value));
    else
        text = string(sprintf('%.15g', value));
    end
end

function words = stateWords(numbers)
    words = ["made", "failed", "withdrawn", "skipped"];
    if nargin > 0, words = words(numbers); end
end

function [states, hasStates] = readStates(sheet, ids, column)
    % The number of each word in the column State, NaN for an empty cell.
    states = NaN(numel(ids), 1);
    hasStates = any(column);
    text = cellTexts(sheet, column);
    [known, number] = ismember(lower(text), stateWords());
    states(known) = number(known);
    wrong = find(text ~= "" & ~known, 1);
    if ~isempty(wrong)
        error('patworks:doe:RunState', ...
            ['Run %s, State: "%s" is no state of a run. Write failed, withdrawn or skipped, or ' ...
            'leave the cell empty. Remarks belong into the column Note.'], ids(wrong), text(wrong));
    end
end

function text = cellTexts(sheet, column)
    % A column as text; empty without the column.
    text = strings(size(sheet.Text, 1), 1);
    if ~any(column), return; end
    text = sheet.Text(:, column);
    number = sheet.Number(:, column);
    text(~isnan(number)) = string(number(~isnan(number)));
    other = sheet.Other(:, column);
    noText = text == "" & other ~= "";
    text(noText) = "a value of type " + other(noText);
end

function notes = bothNotes(notes, new)
    isNew = new ~= "" & new ~= notes;
    joined = isNew & notes ~= "";
    notes(joined) = notes(joined) + "; " + new(joined);
    notes(isNew & ~joined) = new(isNew & ~joined);
end

function [states, lost] = runStates(plan, numbers, hasStates, measured)
    % The state of every run, and LOST: runs that had a result and have none.
    before = strings(numel(numbers), 1);
    if isfield(plan, 'RunStates'), before = reshape(string(plan.RunStates), [], 1); end
    states = before;
    states(hasStates) = "";
    given = ~isnan(numbers);
    states(given) = stateWords(numbers(given));
    isUsed = ~ismember(states, ["failed", "withdrawn", "skipped"]);
    hasValue = any(~isnan(measured), 2);
    lost = isUsed & ~hasValue & before == "made";
    states(isUsed) = "";
    states(isUsed & hasValue | lost) = "made";
end

function made = madeRuns(plan, planned, settings, unread)
    % The settings that the sources give, over those the plan knows.
    made = knownSettings(plan);
    [column, row] = find((settings.Source > 0 & isnan(settings.Value)).', 1);
    if ~isempty(row)
        error('patworks:doe:ResultColumns', ...
            ['Run %s, %s: "%s" cannot be used as a setting. Write a plain number, or one of ' ...
            'the declared labels.'], planned(row), plan.Schema.Names(column), unread(row, column));
    end
    for k = 1:numel(plan.Schema.Names)
        rows = settings.Source(:, k) > 0;
        values = settings.Value(rows, k);
        if plan.Schema.Types(k) == "categorical"
            values = reshape(plan.Schema.Levels{k}(values), [], 1);
        end
        made.(plan.Schema.Names(k))(rows) = values;
    end
end

function made = knownSettings(plan)
    % The settings that were used, as far as the plan knows.
    made = plan.PhysicalRuns;
    if isfield(plan, 'MadeRuns'), made = plan.MadeRuns; end
end

function answer = madeElsewhere(plan)
    % Per run and factor: does the plan know another setting than the planned?
    made = knownSettings(plan);
    answer = false(height(made), numel(plan.Schema.Names));
    for k = 1:numel(plan.Schema.Names)
        name = plan.Schema.Names(k);
        if plan.Schema.Types(k) == "categorical"
            answer(:, k) = string(made.(name)) ~= string(plan.PhysicalRuns.(name));
        else
            answer(:, k) = abs(made.(name) - plan.PhysicalRuns.(name)) > ...
                1e-6*diff(plan.Schema.Bounds(k, :));
        end
    end
end

function sheet = readSheet(source)
    % Names (1-by-c), and per cell Number (NaN if not stored as a number),
    % Text ("" if there is none) and Other (type of a cell that is neither a
    % number nor text; for a date or TRUE, Text says what it holds).
    if istable(source)
        sheet = tableSheet(source);
        return
    end
    if ~(ischar(source) && isrow(source) || isstring(source) && isscalar(source)) || ...
            ismissing(string(source)) || strlength(source) == 0
        error('patworks:doe:ResultsFile','Supply a file name or a table with the results.');
    end
    file = string(source);
    if ~isfile(file)
        error('patworks:doe:ResultsFile','The results file does not exist: %s', file);
    end
    [~, ~, extension] = fileparts(file);
    switch lower(extension)
        case {".csv", ".txt", ".tsv"}
            sheet = textSheet(file);
        case {".xlsx", ".xlsm", ".xls"}
            [number, text, other] = sortCells(readcell(file));
            sheet = belowHeader(number, text, other);
        otherwise
            error('patworks:doe:ResultsFile', ...
                'joinResults reads .csv, .txt, .tsv, .xlsx, .xlsm and .xls files.');
    end
end

function sheet = tableSheet(source)
    [count, width] = size(source);
    number = NaN(count, width);
    text = strings(count, width);
    other = strings(count, width);
    for k = 1:width
        value = source{:, k};
        if size(value, 2) ~= 1 || ~ismatrix(value)
            other(:, k) = "array";
        elseif iscell(value)
            [number(:, k), text(:, k), other(:, k)] = sortCells(value);
        elseif isnumeric(value) && isreal(value)
            number(:, k) = double(value);
        elseif isnumeric(value)
            other(:, k) = "complex";
        elseif isstring(value) || iscategorical(value)
            text(:, k) = string(value);
        else
            [text(:, k), other(:, k)] = otherCells(value, count);
        end
    end
    sheet = newSheet(string(source.Properties.VariableNames), number, tidy(text), other);
end

function [number, text, other] = sortCells(cells)
    number = NaN(size(cells));
    text = strings(size(cells));
    other = strings(size(cells));
    for k = 1:numel(cells)
        value = cells{k};
        if isempty(value) || isa(value, 'missing')
            continue
        elseif isnumeric(value) && isscalar(value) && isreal(value)
            number(k) = double(value);
        elseif isnumeric(value) && isscalar(value)
            other(k) = "complex";
        elseif ischar(value) && isrow(value) || isstring(value) && isscalar(value)
            text(k) = string(value);
        else
            [text(k), other(k)] = otherCells(value, 1);
        end
    end
    text = tidy(text);
end

function [text, type] = otherCells(value, count)
    % Text and type of COUNT cells that hold no number and no text. A missing
    % date is an empty cell.
    text = "";
    type = string(class(value));
    if numel(value) ~= count, return; end
    if isdatetime(value)
        absent = isnat(value);
    elseif isduration(value)
        absent = isnan(value);
    elseif islogical(value)
        absent = false(size(value));
    else
        return
    end
    text = string(value);
    type = repmat(type, count, 1);
    text(absent) = "";
    type(absent) = "";
end

function text = tidy(text)
    % No blanks around a cell, no-break spaces included.
    text(ismissing(text)) = "";
    text = strip(replace(replace(text, char(160), " "), char(8239), " "));
end

function sheet = newSheet(names, number, text, other)
    sheet = struct('Names', names, 'Number', number, 'Text', text, 'Other', other, ...
        'Short', false(size(number, 1), 1), 'Delimiter', "");
end

function sheet = belowHeader(number, text, other)
    % The header is the first row with a cell RunID; lines above are titles.
    header = find(any(text == "RunID", 2), 1);
    if isempty(header)
        noRunIDs();
    end
    names = text(header, :);
    numeric = ~isnan(number(header, :));
    names(numeric) = string(number(header, numeric));
    rows = header+1:size(text, 1);
    sheet = newSheet(names, number(rows, :), text(rows, :), other(rows, :));
end

function sheet = textSheet(file)
    % Own reader: every cell stays text, so that no number is interpreted
    % before the rule for commas has seen the whole file. The delimiter is
    % the one that gives a column RunID.
    content = fileText(file);
    for delimiter = [",", ";", string(char(9))]
        [rows, complete] = splitRows(content, char(delimiter));
        header = find(cellfun(@(cells) any(tidy(cells) == "RunID"), rows), 1);
        if ~isempty(header)
            break
        end
    end
    if isempty(header)
        noRunIDs();
    end
    if ~complete
        error('patworks:doe:ResultColumns', ...
            'A quotation mark in the file is never closed, so its rows cannot be told apart.');
    end
    names = tidy(rows{header});
    rows = rows(header+1:end);
    width = numel(names);
    text = strings(numel(rows), width);
    short = false(numel(rows), 1);
    for k = 1:numel(rows)
        cells = tidy(rows{k});
        used = min(width, numel(cells));
        % Between commas an empty cell too many is a sign as well: "85,3"
        % typed in a row that ends in empty cells pushes one of them out.
        tooMany = any(cells(used+1:end) ~= "") || ...
            delimiter == "," && numel(cells) > width && any(cells ~= "");
        if tooMany
            error('patworks:doe:ResultColumns', ...
                ['Row %d below the column names (%s) has %d cells for %d columns. ' ...
                'In a file with commas between the columns, put a number with a ' ...
                'decimal comma in quotes or write a decimal point.'], ...
                k, cells(1), numel(cells), width);
        end
        text(k, 1:used) = cells(1:used);
        short(k) = used < width;
    end
    sheet = newSheet(names, NaN(size(text)), text, strings(size(text)));
    sheet.Short = short;
    sheet.Delimiter = delimiter;
end

function content = fileText(file)
    descriptor = fopen(file, 'r');
    if descriptor < 0
        error('patworks:doe:ResultsFile','The results file cannot be opened: %s', file);
    end
    cleanup = onCleanup(@() fclose(descriptor)); %#ok<NASGU>
    bytes = reshape(fread(descriptor, Inf, '*uint8'), 1, []);
    encoding = 'UTF-8';
    if numel(bytes) >= 3 && isequal(bytes(1:3), uint8([239 187 191]))
        bytes(1:3) = [];
    elseif numel(bytes) >= 2 && isequal(bytes(1:2), uint8([255 254]))
        encoding = 'UTF-16LE';
        bytes(1:2) = [];
    elseif numel(bytes) >= 2 && isequal(bytes(1:2), uint8([254 255]))
        encoding = 'UTF-16BE';
        bytes(1:2) = [];
    end
    if isempty(bytes)
        noRunIDs();
    end
    content = native2unicode(bytes, encoding);
    if strcmp(encoding, 'UTF-8') && ~isequal(unicode2native(content, encoding), bytes)
        content = native2unicode(bytes, 'windows-1252');   % CSV of an older spreadsheet
    end
    content = strrep(strrep(content, [char(13) newline], newline), char(13), newline);
end

function [rows, complete] = splitRows(content, delimiter)
    % Rows of cells. A quoted cell can hold delimiters, line breaks and
    % doubled quotation marks.
    rows = cell(sum(content == newline)+1, 1);
    count = 0;
    cells = strings(1, 0);
    buffer = blanks(numel(content));
    used = 0;
    quoted = false;
    position = 1;
    while position <= numel(content)
        letter = content(position);
        if quoted && letter == '"'
            if position < numel(content) && content(position+1) == '"'
                used = used + 1;
                buffer(used) = '"';
                position = position + 1;
            else
                quoted = false;
            end
        elseif ~quoted && letter == '"' && all(buffer(1:used) == ' ')
            quoted = true;
        elseif ~quoted && (letter == delimiter || letter == newline)
            cells(end+1) = string(buffer(1:used)); %#ok<AGROW>
            used = 0;
            if letter == newline
                count = count + 1;
                rows{count} = cells;
                cells = strings(1, 0);
            end
        else
            used = used + 1;
            buffer(used) = letter;
        end
        position = position + 1;
    end
    count = count + 1;
    rows{count} = [cells, string(buffer(1:used))];
    rows = rows(1:count);
    complete = ~quoted;
end

function sheet = checkedSheet(sheet)
    % Drop empty rows and columns without a name; every column that is left
    % has a name of its own.
    if nnz(sheet.Names == "RunID") ~= 1
        noRunIDs();
    end
    % How writetable writes a missing number, date or category. readtable makes
    % NaN of every column that is still empty, State and Note included.
    sheet.Text(ismember(sheet.Text, ["NaN", "NaT", "<undefined>"])) = "";
    filled = ~isnan(sheet.Number) | sheet.Text ~= "" | sheet.Other ~= "";
    named = sheet.Names ~= "";
    nameless = find(any(filled, 1) & ~named, 1);
    if ~isempty(nameless)
        error('patworks:doe:ResultColumns','Column %d has values but no name.', nameless);
    end
    [~, first] = unique(sheet.Names, 'stable');
    repeated = named;
    repeated(first) = false;
    if any(repeated)
        error('patworks:doe:ResultColumns','More than one column is called %s.', ...
            shortList(unique(sheet.Names(repeated))));
    end
    rows = any(filled, 2);
    sheet.Names = sheet.Names(named);
    sheet.Number = sheet.Number(rows, named);
    sheet.Text = sheet.Text(rows, named);
    sheet.Other = sheet.Other(rows, named);
    sheet.Short = sheet.Short(rows);
end

function noRunIDs()
    error('patworks:doe:ResultColumns', ...
        ['The results need one column called RunID, with the run IDs of the plan. ' ...
        'Fill the run sheet written by exportPlan, or copy its RunID column.']);
end

function [responses, automatic] = responseColumns(requested, candidates)
    automatic = isempty(requested) && ~ischar(requested) && ~isstring(requested);
    if automatic
        responses = candidates;
        if isempty(responses)
            error('patworks:doe:ResultColumns', ...
                'There is no result: every column is a factor or a run sheet column.');
        end
    else
        if ~(isstring(requested) || ischar(requested) && isrow(requested) || iscellstr(requested))
            error('patworks:doe:ResultColumns','ResponseNames must be text: column names.');
        end
        responses = reshape(string(requested), 1, []);
        if isempty(responses) || numel(unique(responses)) ~= numel(responses)
            error('patworks:doe:ResultColumns','ResponseNames must name different columns.');
        end
        unknown = responses(~ismember(responses, candidates));
        if ~isempty(unknown)
            error('patworks:doe:ResultColumns', ...
                '%s is no result column. The result columns are: %s.', ...
                shortList(unknown), shortList(candidates));
        end
    end
    if any(strlength(responses) > namelengthmax)
        error('patworks:doe:ResultColumns', ...
            'A result column has a name longer than %d characters.', namelengthmax);
    end
end

function [ids, run] = matchedRuns(sheet, planned)
    column = sheet.Names == "RunID";
    ids = sheet.Text(:, column);
    number = sheet.Number(:, column);
    ids(~isnan(number)) = string(number(~isnan(number)));
    empty = find(ids == "", 1);
    if ~isempty(empty)
        above = "the first row";
        if empty > 1
            above = "the row after " + ids(empty-1);
        end
        error('patworks:doe:RunIdentity','A row has values but no RunID: %s.', above);
    end
    [known, run] = ismember(ids, planned);
    if any(~known)
        error('patworks:doe:ExtraRunID','The plan has no run %s.', shortList(ids(~known)));
    end
    [~, first] = unique(ids, 'stable');
    repeated = true(size(ids));
    repeated(first) = false;
    if any(repeated)
        error('patworks:doe:DuplicateRunID', ...
            '%s is there more than once. Keep one row per run.', ...
            shortList(unique(ids(repeated))));
    end
end

function [cells, pointSeen, commaSeen] = compareSettings(sheet, plan, run, columns)
    % Compare the factor cells with the plan. A text is a change when no
    % reading of it equals the planned value. The reading that does equal it
    % shows which decimal mark the sheet has. CELLS has one column per factor
    % of the plan: Given (not empty), Changed, Repeats (it is the planned
    % value, or the one in MadeRuns), Value (that value where it repeats one, a
    % stored number, or the number of a label) and, for a changed text, its two
    % readings.
    made = knownSettings(plan);
    empty = NaN(numel(run), numel(plan.Schema.Names));
    cells = struct('Given', ~isnan(empty), 'Changed', ~isnan(empty), ...
        'Repeats', ~isnan(empty), 'Value', empty, ...
        'AsPoint', empty, 'AsComma', empty, 'Text', strings(size(empty)));
    pointSeen = false;
    commaSeen = false;
    for column = columns
        name = sheet.Names(column);
        settings = plan.PhysicalRuns.(name);
        settings = settings(run);
        known = made.(name);
        known = known(run);
        text = sheet.Text(:, column);
        number = sheet.Number(:, column);
        factor = find(plan.Schema.Names == name);
        blank = text == "" & isnan(number) & sheet.Other(:, column) == "";
        if plan.Schema.Types(factor) == "categorical"
            text(~isnan(number)) = string(number(~isnan(number)));
            same = text == strip(string(settings));
            repeats = same | text == strip(string(known));
            [isLabel, value] = ismember(text, strip(plan.Schema.Levels{factor}));
            value(~isLabel) = NaN;
        else
            tolerance = 1e-6*diff(plan.Schema.Bounds(factor, :));
            [asPoint, asComma] = readings(text);
            isPlanned = abs([asPoint, asComma, number] - settings) <= tolerance;
            fits = isPlanned | abs([asPoint, asComma, number] - known) <= tolerance;
            same = any(isPlanned, 2);
            repeats = any(fits, 2);
            pointSeen = pointSeen || ...
                any(~isnan(asPoint) & (isnan(asComma) | fits(:, 1) & ~fits(:, 2)));
            commaSeen = commaSeen || ...
                any(~isnan(asComma) & (isnan(asPoint) | fits(:, 2) & ~fits(:, 1)));
            value = number;
            value(isinf(value)) = NaN;
            value(repeats) = known(repeats);
            value(same) = settings(same);
            cells.AsPoint(:, factor) = asPoint;
            cells.AsComma(:, factor) = asComma;
        end
        cells.Given(:, factor) = ~blank;
        cells.Changed(:, factor) = ~(same | blank);
        cells.Repeats(:, factor) = repeats;
        cells.Value(:, factor) = value;
        other = sheet.Other(:, column);
        text(other ~= "") = "a value of type " + other(other ~= "");
        text(isinf(number)) = "Inf";
        cells.Text(:, factor) = text;
    end
end

function [value, unread] = usedSettings(cells, mark)
    % The setting in every factor cell. A changed text is read as readValues
    % reads a result; NaN, and the text in UNREAD, where that gives no number.
    value = cells.Value;
    isOpen = cells.Given & isnan(value);
    onlyPoint = ~isnan(cells.AsPoint) & isnan(cells.AsComma);
    onlyComma = ~isnan(cells.AsComma) & isnan(cells.AsPoint);
    twoWays = ~isnan(cells.AsPoint) & ~isnan(cells.AsComma);
    equal = twoWays & cells.AsPoint == cells.AsComma;
    withComma = contains(cells.Text, ",");
    takePoint = isOpen & (onlyPoint | equal | ...
        twoWays & ~withComma & (mark == "point" | mark == "unknown"));
    takeComma = isOpen & ~takePoint & (onlyComma | twoWays & withComma & mark == "comma");
    value(takePoint) = cells.AsPoint(takePoint);
    value(takeComma) = cells.AsComma(takeComma);
    unread = strings(size(value));
    isUnread = cells.Given & isnan(value);
    unread(isUnread) = cells.Text(isUnread);
end

function checkShortRows(sheet, ids, changed, columns, isNote)
    % Spreadsheets leave out empty cells at the end of a row. In a file with
    % commas between the columns, such a row could also hide a number typed
    % without quotes: "85,3", "1.234,5" or "1,234.5" in two cells. The left
    % part is then a whole number, perhaps with points between thousands. The
    % right part is digits only, or three digits before a decimal point. A note
    % before the results can lose the end of any number: "it was 80,5".
    if sheet.Delimiter ~= ","
        return
    end
    neighbours = columns(2:end) - columns(1:end-1) == 1;
    fromNote = isNote(columns(1:end-1));
    for row = reshape(find(sheet.Short), 1, [])
        before = sheet.Text(row, columns(1:end-1));
        left = isLike(before, '^[+-]?\d+(?:[.]\d{3})*$') | fromNote & isLike(before, '\d$');
        right = isLike(sheet.Text(row, columns(2:end)), ...
            '^(?:\d+|\d{3}[.]\d+)(?:[eE][+-]?\d+)?$');
        if changed(row) || any(left & right & neighbours)
            error('patworks:doe:ResultColumns', ...
                ['Run %s has fewer cells than there are columns, so a comma inside a number ' ...
                'may have split it in two. Put numbers with a comma in quotes or write only ' ...
                'a decimal point, and add the missing commas at the end of the row.'], ...
                ids(row));
        end
    end
end

function [values, mark] = readValues(sheet, columns, ids, pointSeen, commaSeen, automatic)
    % The numbers of the result columns. What a comma means is decided once
    % for all of them.
    text = sheet.Text(:, columns);
    number = sheet.Number(:, columns);
    other = sheet.Other(:, columns);
    [asPoint, asComma] = readings(text);
    grouped = isLike(text, '^[+-]?[1-9]\d{0,2}(?:(?:,\d{3}){2,}|(?:[.]\d{3}){2,})$');
    onlyPoint = ~isnan(asPoint) & isnan(asComma) & ~grouped;
    onlyComma = ~isnan(asComma) & isnan(asPoint) & ~grouped;
    mark = whichMark(any(onlyPoint, 'all'), any(onlyComma, 'all'));
    if mark == "unknown"                      % no result settles it
        mark = whichMark(pointSeen, commaSeen || sheet.Delimiter == ";");
    end
    twoWays = ~isnan(asPoint) & ~isnan(asComma) & asPoint ~= asComma;
    withComma = contains(text, ",");
    takeComma = onlyComma | twoWays & withComma & mark == "comma";
    takePoint = ~isnan(asPoint) & ~twoWays | ...
        twoWays & ~withComma & (mark == "point" | mark == "unknown");
    values = number;
    values(takePoint) = asPoint(takePoint);
    values(takeComma) = asComma(takeComma);

    noNumber = text ~= "" & isnan(asPoint) & isnan(asComma);
    unclear = twoWays & ~takePoint & ~takeComma;
    [k, row] = find((grouped | noNumber | unclear | other ~= "" | isinf(number)).', 1);
    if isempty(row)
        return
    end
    cellText = text(row, k);
    where = "Run " + ids(row) + ", " + sheet.Names(columns(k));
    hint = "";
    if automatic
        hint = " If the column holds no results, name the ones that do with ResponseNames.";
    end
    if unclear(row, k)
        asDecimal = asPoint(row, k);
        asWhole = asComma(row, k);
        if withComma(row, k)
            [asDecimal, asWhole] = deal(asWhole, asDecimal);
        end
        separator = ".";
        if mark == "comma"
            separator = ",";
        end
        % A fourth decimal makes the decimal reading the only one.
        error('patworks:doe:ResultColumns', ...
            '%s: "%s" can be read as %.15g or %.15g. Write %s or %.15g, whichever is right.', ...
            where, cellText, asDecimal, asWhole, ...
            replace(replace(cellText, ",", separator), ".", separator) + "0", asWhole);
    elseif grouped(row, k)
        error('patworks:doe:ResultColumns', ...
            '%s: "%s" has thousands separators. Write the number without them.', where, cellText);
    elseif other(row, k) == "datetime"
        error('patworks:doe:ResultColumns', ...
            ['%s holds a date, not a number. The spreadsheet may have turned a number ' ...
            'into a date.%s'], where, hint);
    elseif other(row, k) ~= ""
        error('patworks:doe:ResultColumns', ...
            '%s holds a value of type %s, not a number.%s', where, other(row, k), hint);
    elseif isinf(number(row, k))
        error('patworks:doe:ResultColumns','%s is not finite.', where);
    end
    error('patworks:doe:ResultColumns', ...
        '%s: "%s" is not a number. Leave the cell empty if nothing was measured.%s', ...
        where, cellText, hint);
end

function mark = whichMark(point, comma)
    if point && comma
        mark = "mixed";
    elseif point
        mark = "point";
    elseif comma
        mark = "comma";
    else
        mark = "unknown";
    end
end

function [asPoint, asComma] = readings(text)
    % The value of each text with a decimal point and with a decimal comma,
    % NaN where that reading is impossible. "1.234" has both (1.234, 1234).
    asPoint = reading(text, '.', ',');
    asComma = reading(text, ',', '.');
end

function value = reading(text, decimal, separator)
    plain = ['^[+-]?(?:\d+(?:[' decimal ']\d+)?|[' decimal ']\d+)(?:[eE][+-]?\d+)?$'];
    withThousands = ['^[+-]?[1-9]\d{0,2}(?:[' separator ']\d{3})+(?:[' decimal ']\d+)?$'];
    value = NaN(size(text));
    valid = isLike(text, plain) | isLike(text, withThousands);
    if any(valid, 'all')
        value(valid) = str2double(replace(erase(text(valid), separator), decimal, "."));
        value(isinf(value)) = NaN;
    end
end

function found = isLike(text, pattern)
    found = false(size(text));
    if ~isempty(text)
        found(:) = ~cellfun(@isempty, regexp(cellstr(text), pattern, 'once'));
    end
end

function text = shortList(names)
    % Up to five names, then how many more there are.
    names = reshape(names, 1, []);
    text = strjoin(names(1:min(5, end)), ", ");
    if numel(names) > 5
        text = text + " and " + (numel(names) - 5) + " more";
    end
end
