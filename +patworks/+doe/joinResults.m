function [results, info] = joinResults(plan, source, options)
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
    %   Inputs:
    %       PLAN      - struct from patworks.doe.design
    %       FILE or T - .csv, .txt, .tsv, .xlsx, .xlsm or .xls file (first
    %                   sheet), or a table. One row holds the column names,
    %                   with a column RunID, and one row follows per run.
    %
    %   Options:
    %       ResponseNames - columns with results (default []: every column
    %                       that is not a factor or a run sheet column)
    %
    %   Result:
    %       RESULTS - table with RunID and one numeric column per result, one
    %                 row per planned run in standard order; NaN where nothing
    %                 is measured
    %       INFO    - struct: ResponseNames, NumMeasured (runs with a value,
    %                 per result), MissingRunIDs (runs without any value),
    %                 ChangedSettings (runs whose factor cells differ from the
    %                 plan by more than 1e-6 of the factor range), DecimalMark
    %                 ("point", "comma", "mixed" or "unknown")
    %
    %   Notes:
    %       Results must be numbers. An empty cell or NaN means not measured.
    %       Any other text, such as "<0.05", "n/a", "12 %" or a date, is an
    %       error that names the run and the column; nothing is guessed.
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
    %       columns. A split number that fills the row exactly cannot be told
    %       from two results; with decimal commas, use quotes or semicolons
    %       between the columns.
    %
    %       Give the file rather than a table from readtable, which has already
    %       decided what the commas mean. Cells that a workbook stores as
    %       numbers are taken as they are; a cell formatted as a percentage
    %       holds 0.853 where it shows 85.3 %.
    %
    %       Factor cells are only compared with the plan. A difference gives
    %       the warning patworks:doe:SettingsDiffer; the planned settings stay
    %       in force. If a run was done at other settings, plan it as such
    %       (ForcedRuns of design) or leave it out.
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
    %   See also exportPlan, planRunSheet, joinSpectra, fitResponseSurface
    arguments
        plan (1,1) struct
        source
        options.ResponseNames = []
    end
    planned = reshape(string(plan.RunIDs), [], 1);
    if numel(unique(planned)) ~= numel(planned)
        error('patworks:doe:RunIdentity','Planned run IDs must be unique.');
    end
    schema = plan.Schema;
    sheet = checkedSheet(readSheet(source));
    names = sheet.Names;
    isFactor = ismember(names, schema.Names);
    isResult = ~isFactor & ~ismember(names, ["RunID", "Block", "StandardOrder", "RunOrder", ...
        "RunType", "ReplicateGroup", "ReplicateIndex", "WholePlot"]);
    [responses, automatic] = responseColumns(options.ResponseNames, names, isResult);
    [ids, run] = matchedRuns(sheet, planned);

    [changed, pointSeen, commaSeen] = compareSettings(sheet, plan, run, find(isFactor));
    checkShortRows(sheet, ids, changed, find(isResult));

    [~, columns] = ismember(responses, names);
    [values, mark] = readValues(sheet, columns, ids, pointSeen, commaSeen, automatic);
    measured = NaN(numel(planned), numel(responses));
    measured(run, :) = values;
    results = [table(planned, VariableNames="RunID"), ...
        array2table(measured, VariableNames=responses)];
    info = struct('ResponseNames', responses, 'NumMeasured', sum(~isnan(measured), 1), ...
        'MissingRunIDs', planned(all(isnan(measured), 2)), ...
        'ChangedSettings', planned(ismember(planned, ids(changed))), 'DecimalMark', mark);
    if any(changed)
        warning('patworks:doe:SettingsDiffer', ...
            'The settings of %s differ from the plan; the planned settings are used.', ...
            shortList(info.ChangedSettings));
    end
end

function sheet = readSheet(source)
    % Names (1-by-c), and per cell Number (NaN if not stored as a number),
    % Text ("" if not text) and Other (type of a cell that is neither).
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
            other(:, k) = string(class(value));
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
            other(k) = string(class(value));
        end
    end
    text = tidy(text);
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

function [responses, automatic] = responseColumns(requested, names, isResult)
    automatic = isempty(requested) && ~ischar(requested) && ~isstring(requested);
    if automatic
        responses = names(isResult);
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
        unknown = responses(~ismember(responses, names(isResult)));
        if ~isempty(unknown)
            error('patworks:doe:ResultColumns', ...
                '%s is no result column. The result columns are: %s.', ...
                shortList(unknown), shortList(names(isResult)));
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

function [changed, pointSeen, commaSeen] = compareSettings(sheet, plan, run, columns)
    % Compare the factor cells with the plan. A text is a change when no
    % reading of it equals the planned value. The reading that does equal it
    % shows which decimal mark the sheet has.
    changed = false(numel(run), 1);
    pointSeen = false;
    commaSeen = false;
    for column = columns
        name = sheet.Names(column);
        settings = plan.PhysicalRuns.(name);
        settings = settings(run);
        text = sheet.Text(:, column);
        number = sheet.Number(:, column);
        factor = find(plan.Schema.Names == name);
        if plan.Schema.Types(factor) == "categorical"
            text(~isnan(number)) = string(number(~isnan(number)));
            same = text == strip(string(settings));
        else
            tolerance = 1e-6*diff(plan.Schema.Bounds(factor, :));
            [asPoint, asComma] = readings(text);
            pointFits = abs(asPoint - settings) <= tolerance;
            commaFits = abs(asComma - settings) <= tolerance;
            same = pointFits | commaFits | abs(number - settings) <= tolerance;
            pointSeen = pointSeen || ...
                any(~isnan(asPoint) & (isnan(asComma) | pointFits & ~commaFits));
            commaSeen = commaSeen || ...
                any(~isnan(asComma) & (isnan(asPoint) | commaFits & ~pointFits));
        end
        blank = text == "" & isnan(number) & sheet.Other(:, column) == "";
        changed = changed | ~(same | blank);
    end
end

function checkShortRows(sheet, ids, changed, columns)
    % Spreadsheets leave out empty cells at the end of a row. In a file with
    % commas between the columns, such a row could also hide a number typed
    % without quotes: "85,3", "1.234,5" or "1,234.5" in two cells. The left
    % part is then a whole number, perhaps with points between thousands. The
    % right part is digits only, or three digits before a decimal point.
    if sheet.Delimiter ~= ","
        return
    end
    neighbours = columns(2:end) - columns(1:end-1) == 1;
    for row = reshape(find(sheet.Short), 1, [])
        left = isLike(sheet.Text(row, columns(1:end-1)), '^[+-]?\d+(?:[.]\d{3})*$');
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
    text(text == "NaN") = "";                 % how writetable writes a missing number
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
