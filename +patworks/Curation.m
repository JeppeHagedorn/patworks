classdef Curation
    %Curation - Record of manual data curation: cut axis ranges and excluded samples
    %   C = patworks.Curation() is an empty record of the decisions a
    %   chemometrician makes by hand on a data set: axis ranges to cut (the
    %   equivalent of X = X(:, 1:250)) and scans to leave out (an air
    %   spectrum, a failed scan), each with an optional reason. apply(C, D)
    %   derives the curated data from the untouched original D, so the
    %   original is never lost and every decision can be reviewed or undone.
    %
    %   Nothing is automatic: a Curation applies no rule, never uses the
    %   responses and decides nothing itself. It only records what you
    %   tell it. patworks.app.Data builds one interactively and hands it
    %   back; the same methods work in a script.
    %
    %   Properties (read-only):
    %       ExcludedRanges  - n-by-2 axis ranges [low high] to cut, in axis
    %                         units, inclusive, sorted and without overlaps
    %       ExcludedSamples - table with one row per excluded scan:
    %                         SampleID (string), Occurrence (which scan
    %                         with that SampleID, 1-based, in row order of
    %                         the data) and Reason (string), in the order
    %                         they were excluded
    %
    %   Methods (each returns a new Curation; value semantics):
    %       excludeRange(C, LOW, HIGH)  - cut the axis values in [LOW, HIGH]
    %                                     (either order); overlapping cuts
    %                                     merge into one range
    %       includeRange(C, LOW, HIGH)  - put the axis values in [LOW, HIGH]
    %                                     back (may split a cut in two)
    %       excludeSamples(C, IDS, Occurrence=K, Reason=R) - leave scans
    %                                     out by SampleID; K says which
    %                                     scan of a replicated ID (default
    %                                     1), R why (default ""); each one
    %                                     value for all or one per ID.
    %                                     Excluding a scan again replaces
    %                                     its reason
    %       excludeRows(C, D, ROWS, Reason=R) - leave the scans in rows
    %                                     ROWS of the data D out
    %       includeSamples(C, IDS, Occurrence=K) - take excluded scans
    %                                     back (all scans of IDS when K is
    %                                     not given)
    %   Use:
    %       apply(C, D)                 - the curated patworks.SpectralData
    %       keepColumns(C, AXIS)        - logical row: axis values outside
    %                                     every cut range
    %       keepRows(C, D)              - logical column: rows of D that
    %                                     are not excluded
    %       generateCode(C, NAME, D)    - script lines that derive the same
    %                                     curated data from the variable NAME
    %
    %   Notes:
    %       Exclusion is per scan. A scan is named by its Samples.SampleID
    %       (compared as strings, so a numeric ID 17 is "17") and its
    %       occurrence among the rows with that ID, so one bad replicate
    %       scan goes and the others stay. Ranges are in axis units and
    %       work on ascending and descending axes alike. Guide:
    %       docs/DATA.md.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       c = patworks.Curation();
    %       c = excludeRange(c, 1880, 2250);
    %       c = excludeSamples(c, d.SampleID(3), Reason="air spectrum");
    %       curated = apply(c, d);
    %       disp(generateCode(c, "d", d))
    %
    %   See also patworks.SpectralData, patworks.SpectralData/window,
    %       patworks.SpectralData/rows

    properties (SetAccess = private)
        ExcludedRanges (:,2) double = zeros(0, 2)   % Cut axis ranges [low high], inclusive
        ExcludedSamples table = table()             % SampleID, Occurrence and Reason of each excluded scan
    end

    methods
        function obj = Curation()
            %Curation - An empty record: nothing cut, no scan excluded
            obj.ExcludedSamples = table(strings(0, 1), zeros(0, 1), strings(0, 1), ...
                'VariableNames', {'SampleID', 'Occurrence', 'Reason'});
        end

        function obj = excludeRange(obj, low, high)
            %excludeRange - Cut the axis values in [LOW, HIGH]
            %   C = excludeRange(C, LOW, HIGH) records the inclusive range
            %   [LOW, HIGH] (in axis units, either order) as cut. A range
            %   that overlaps or touches a recorded one merges with it.
            %
            %   See also includeRange, keepColumns
            arguments
                obj (1,1) patworks.Curation
                low (1,1) {mustBeNumeric, mustBeReal}
                high (1,1) {mustBeNumeric, mustBeReal}
            end
            range = checkedRange(low, high);
            ranges = [obj.ExcludedRanges; range];
            obj.ExcludedRanges = mergeRanges(ranges);
        end

        function obj = includeRange(obj, low, high)
            %includeRange - Put the axis values in [LOW, HIGH] back
            %   C = includeRange(C, LOW, HIGH) removes the inclusive range
            %   [LOW, HIGH] from the cut ranges: a cut inside it disappears,
            %   a cut that reaches into it is shortened and a cut that
            %   contains it is split in two. The values just outside
            %   [LOW, HIGH] stay cut: a shortened cut ends at the largest
            %   number below LOW (or starts at the smallest above HIGH).
            %
            %   See also excludeRange
            arguments
                obj (1,1) patworks.Curation
                low (1,1) {mustBeNumeric, mustBeReal}
                high (1,1) {mustBeNumeric, mustBeReal}
            end
            range = checkedRange(low, high);
            kept = zeros(0, 2);
            for k = 1:size(obj.ExcludedRanges, 1)
                cut = obj.ExcludedRanges(k, :);
                if cut(2) < range(1) || cut(1) > range(2)
                    kept(end+1, :) = cut; %#ok<AGROW>
                    continue
                end
                if cut(1) < range(1)
                    kept(end+1, :) = [cut(1), nextBelow(range(1))]; %#ok<AGROW>
                end
                if cut(2) > range(2)
                    kept(end+1, :) = [nextAbove(range(2)), cut(2)]; %#ok<AGROW>
                end
            end
            obj.ExcludedRanges = mergeRanges(kept);
        end

        function obj = excludeSamples(obj, ids, options)
            %excludeSamples - Leave scans out by SampleID, with an optional reason
            %   C = excludeSamples(C, IDS) records the scans with SampleID
            %   in IDS (text or numbers) as excluded. Exclusion is per scan:
            %   when replicate scans share a SampleID, Occurrence names
            %   which one (1 is the first row with that ID in the data, 2
            %   the second, ...). A sample with a unique SampleID has
            %   Occurrence 1, the default.
            %   C = excludeSamples(C, IDS, Occurrence=K, Reason=R): K and R
            %   are one value for all IDs or one per ID. Excluding a scan
            %   again replaces its reason; the order of the record is the
            %   order of exclusion. To leave out every scan of a sample,
            %   list each occurrence (or use excludeRows).
            %
            %   See also excludeRows, includeSamples, keepRows
            arguments
                obj (1,1) patworks.Curation
                ids
                options.Occurrence {mustBeNumeric, mustBeFinite, mustBeInteger, mustBePositive} = 1
                options.Reason {mustBeText} = ""
            end
            ids = sampleIds(ids);
            occurrences = perItem(double(options.Occurrence), numel(ids), ...
                'patworks:curation:Occurrence', "occurrence");
            reasons = perItem(string(options.Reason), numel(ids), ...
                'patworks:curation:Reason', "reason");
            obj = record(obj, ids, occurrences, reasons);
        end

        function obj = excludeRows(obj, data, rows, options)
            %excludeRows - Leave rows of the data out, with an optional reason
            %   C = excludeRows(C, D, ROWS) records the scans in rows ROWS
            %   (row numbers or a logical mask) of the SpectralData D as
            %   excluded, each as its SampleID and Occurrence (which scan
            %   with that ID, in row order of D). Use the data the record
            %   will be applied to. Reason=R is one text for all rows or
            %   one per row.
            %
            %   See also excludeSamples, keepRows
            arguments
                obj (1,1) patworks.Curation
                data (1,1) patworks.SpectralData
                rows {mustBeVector}
                options.Reason {mustBeText} = ""
            end
            [ids, scans] = scansOf(data);
            n = numel(ids);
            if islogical(rows)
                if numel(rows) ~= n
                    error('patworks:curation:Rows', 'A logical mask needs %d values, one per row.', n);
                end
                rows = find(rows);
            elseif ~(isnumeric(rows) && isreal(rows) && all(rows == fix(rows)) && ...
                    all(rows >= 1 & rows <= n))
                error('patworks:curation:Rows', 'Rows must be row numbers from 1 to %d.', n);
            end
            rows = reshape(double(rows), [], 1);
            reasons = perItem(string(options.Reason), numel(rows), ...
                'patworks:curation:Reason', "reason");
            obj = record(obj, ids(rows), scans(rows), reasons);
        end

        function obj = includeSamples(obj, ids, options)
            %includeSamples - Take excluded scans back
            %   C = includeSamples(C, IDS) takes back every excluded scan
            %   whose SampleID is in IDS. includeSamples(C, IDS,
            %   Occurrence=K) takes back only those scans (K one value for
            %   all IDs or one per ID). A sample or scan that is not
            %   excluded is an error (patworks:curation:NotExcluded).
            %
            %   See also excludeSamples
            arguments
                obj (1,1) patworks.Curation
                ids
                options.Occurrence {mustBeNumeric, mustBeFinite, mustBeInteger, mustBePositive} = []
            end
            ids = sampleIds(ids);
            samples = obj.ExcludedSamples;
            if isempty(options.Occurrence)
                unknown = setdiff(ids, samples.SampleID, 'stable');
                if ~isempty(unknown)
                    error('patworks:curation:NotExcluded', ...
                        'No scan of these samples is excluded: %s.', strjoin(unknown.', ", "));
                end
                samples(ismember(samples.SampleID, ids), :) = [];
            else
                occurrences = perItem(double(options.Occurrence), numel(ids), ...
                    'patworks:curation:Occurrence', "occurrence");
                drop = false(height(samples), 1);
                for k = 1:numel(ids)
                    match = samples.SampleID == ids(k) & samples.Occurrence == occurrences(k);
                    if ~any(match)
                        error('patworks:curation:NotExcluded', ...
                            'Scan %d of sample %s is not excluded.', occurrences(k), ids(k));
                    end
                    drop = drop | match;
                end
                samples(drop, :) = [];
            end
            obj.ExcludedSamples = samples;
        end

        function keep = keepColumns(obj, axisValues)
            %keepColumns - Axis values outside every cut range (logical row)
            %   KEEP = keepColumns(C, AXIS) is true for each value of AXIS
            %   that lies outside every range of ExcludedRanges (ranges are
            %   inclusive). The order of AXIS does not matter.
            %
            %   See also apply, keepRows
            arguments
                obj (1,1) patworks.Curation
                axisValues {mustBeNumeric, mustBeReal, mustBeVector}
            end
            keep = keepMask(obj.ExcludedRanges, axisValues);
        end

        function keep = keepRows(obj, data)
            %keepRows - Rows of DATA that are not excluded (logical column)
            %   KEEP = keepRows(C, D) is false for the row of each excluded
            %   scan: the row with its SampleID (compared as text) and
            %   Occurrence, counted in row order of D. An excluded SampleID
            %   that D does not have (patworks:curation:UnknownSampleID) or
            %   an Occurrence beyond the number of scans with that ID in D
            %   (patworks:curation:UnknownScan) is an error: the record
            %   does not belong to D.
            %
            %   See also apply, keepColumns
            arguments
                obj (1,1) patworks.Curation
                data (1,1) patworks.SpectralData
            end
            [ids, scans] = scansOf(data);
            keep = true(numel(ids), 1);
            samples = obj.ExcludedSamples;
            for k = 1:height(samples)
                match = ids == samples.SampleID(k);
                if ~any(match)
                    error('patworks:curation:UnknownSampleID', ...
                        'The data has no sample with SampleID %s.', samples.SampleID(k));
                end
                hit = match & scans == samples.Occurrence(k);
                if ~any(hit)
                    error('patworks:curation:UnknownScan', ...
                        'The data has %d scan(s) with SampleID %s, so no scan %d.', ...
                        nnz(match), samples.SampleID(k), samples.Occurrence(k));
                end
                keep(hit) = false;
            end
        end
        function out = apply(obj, data)
            %apply - The curated data: excluded samples and cut ranges removed
            %   OUT = apply(C, D) returns D without the rows of the excluded
            %   scans (see keepRows) and without the columns whose axis
            %   value lies in a cut range, using SpectralData/rows and
            %   SpectralData/select. D itself is unchanged. An unknown
            %   SampleID (patworks:curation:UnknownSampleID), a scan that D
            %   does not have (patworks:curation:UnknownScan) or a result
            %   without rows or columns (patworks:curation:EmptyResult) is
            %   an error.
            %
            %   See also generateCode, keepRows, keepColumns
            arguments
                obj (1,1) patworks.Curation
                data (1,1) patworks.SpectralData
            end
            rowsKept = obj.keepRows(data);
            columnsKept = obj.keepColumns(data.Axis);
            if ~any(rowsKept)
                error('patworks:curation:EmptyResult', 'Every sample is excluded.');
            end
            if ~any(columnsKept)
                error('patworks:curation:EmptyResult', 'Every axis value is cut.');
            end
            % The same calls, in the same order, as generateCode writes.
            out = data;
            if ~isempty(obj.ExcludedSamples.SampleID)
                out = out.rows(rowsKept);
            end
            if ~all(columnsKept)
                out = out.select(':', columnsKept);
            end
        end

        function code = generateCode(obj, variableName, data)
            %generateCode - Script lines that derive the curated data
            %   CODE = generateCode(C, NAME) returns MATLAB lines (a string)
            %   that make NAME + "Curated" from the SpectralData variable
            %   NAME with public SpectralData methods only: the excluded
            %   scans as a SampleID/occurrence list (their reasons as
            %   comments) through rows, then the cut ranges as a column
            %   mask through select. Running them gives a result identical
            %   (isequal) to apply(C, NAME).
            %
            %   CODE = generateCode(C, NAME, D) also checks the record
            %   against D (as apply does) and, knowing the data, writes
            %   simpler code: when every excluded sample has a single scan
            %   in D, a plain list of SampleIDs; when the kept axis values
            %   are one unbroken stretch of D's axis, window(LOW, HIGH)
            %   instead of the mask. Pass D when you have it.
            %
            %   See also apply
            arguments
                obj (1,1) patworks.Curation
                variableName {mustBeTextScalar} = "data"
                data = []
            end
            name = string(variableName);
            if ~isvarname(name)
                error('patworks:curation:VariableName', ...
                    '"%s" is not a valid MATLAB variable name.', name);
            end
            if ~isempty(data)
                if ~isa(data, 'patworks.SpectralData') || ~isscalar(data)
                    error('patworks:curation:Data', 'D must be one patworks.SpectralData.');
                end
                obj.apply(data);   % the same checks, the same errors
            end
            out = name + "Curated";
            samples = obj.ExcludedSamples;
            ranges = obj.ExcludedRanges;
            lines = "% Data curation: " + plural(height(samples), "scan") + " excluded, " + ...
                plural(size(ranges, 1), "axis range") + " cut";
            source = name;
            if height(samples) > 0
                if singleScans(samples, data)
                    lines = [lines, idLines(samples)];
                    lines(end+1) = out + " = " + source + ".rows(~ismember(string(" + source + ...
                        ".SampleID), excluded));";
                else
                    lines = [lines, scanLines(samples)];
                    lines(end+1) = "ids = string(" + source + ".SampleID);";
                    lines(end+1) = "scan = arrayfun(@(k) nnz(ids(1:k) == ids(k)), (1:numel(ids)).');" + ...
                        "   % 1, 2, ... for the scans of one SampleID";
                    lines(end+1) = out + " = " + source + ".rows(~ismember(ids + ""/"" + scan, " + ...
                        "excluded(:, 1) + ""/"" + excluded(:, 2)));";
                end
                source = out;
            end
            if ~isempty(ranges)
                lines = [lines, columnLines(ranges, source, out, data)];
                source = out;
            end
            if source == name
                lines(end+1) = out + " = " + name + ";   % nothing curated";
            end
            code = strjoin(lines, newline);
        end
    end

    methods (Access = private)
        function obj = record(obj, ids, occurrences, reasons)
            % Add the scans (ID, occurrence) in order; a scan recorded
            % before keeps its place and takes the new reason.
            reasons(ismissing(reasons)) = "";
            samples = obj.ExcludedSamples;
            for k = 1:numel(ids)
                match = samples.SampleID == ids(k) & samples.Occurrence == occurrences(k);
                if any(match)
                    samples.Reason(match) = reasons(k);
                else
                    samples(end+1, :) = {ids(k), occurrences(k), reasons(k)}; %#ok<AGROW>
                end
            end
            obj.ExcludedSamples = samples;
        end
    end
end

function keep = keepMask(ranges, axisValues)
    % True for the axis values outside every inclusive range.
    axisValues = reshape(double(axisValues), 1, []);
    keep = true(1, numel(axisValues));
    for k = 1:size(ranges, 1)
        keep = keep & ~(axisValues >= ranges(k, 1) & axisValues <= ranges(k, 2));
    end
end

function range = checkedRange(low, high)
    range = double([low, high]);
    if ~all(isfinite(range))
        error('patworks:curation:InvalidRange', 'A range needs two finite axis values.');
    end
    range = sort(range);
end

function merged = mergeRanges(ranges)
    % Sorted by low end; overlapping or touching ranges become one.
    merged = zeros(0, 2);
    if isempty(ranges)
        return
    end
    ranges = sortrows(ranges);
    merged = ranges(1, :);
    for k = 2:size(ranges, 1)
        if ranges(k, 1) <= merged(end, 2)
            merged(end, 2) = max(merged(end, 2), ranges(k, 2));
        else
            merged(end+1, :) = ranges(k, :); %#ok<AGROW>
        end
    end
end

function ids = sampleIds(ids)
    % SampleIDs as a string column, compared as text.
    if ~(isnumeric(ids) || islogical(ids) || isstring(ids) || ischar(ids) || ...
            iscellstr(ids) || iscategorical(ids)) %#ok<ISCLSTR>
        error('patworks:curation:SampleID', 'Sample IDs must be text or numbers.');
    end
    if ischar(ids)
        ids = string(ids);
    end
    if ~isempty(ids) && ~isvector(ids)
        error('patworks:curation:SampleID', 'Sample IDs must be a vector.');
    end
    ids = reshape(string(ids), [], 1);
    if any(ismissing(ids))
        error('patworks:curation:SampleID', 'Sample IDs must not be missing.');
    end
end

function value = nextBelow(x)
    % The largest double below X.
    if x == 0
        value = -realmin * eps;   % the smallest subnormal, negated
    elseif x > 0
        value = typecast(typecast(x, 'int64') - 1, 'double');
    else
        value = typecast(typecast(x, 'int64') + 1, 'double');
    end
end

function value = nextAbove(x)
    % The smallest double above X.
    value = -nextBelow(-x);
end

function text = plural(count, noun)
    text = count + " " + noun;
    if count ~= 1
        text = text + "s";
    end
end

function [ids, scans] = scansOf(data)
    % SampleIDs as a string column and the occurrence of each row among
    % the rows with its ID (1, 2, ... in row order).
    ids = reshape(string(data.SampleID), [], 1);
    scans = zeros(numel(ids), 1);
    [~, ~, group] = unique(ids, 'stable');
    counts = zeros(max([group; 0]), 1);
    for k = 1:numel(ids)
        counts(group(k)) = counts(group(k)) + 1;
        scans(k) = counts(group(k));
    end
end

function values = perItem(values, count, identifier, noun)
    % One value for all items or one per item, as a column.
    values = reshape(values, [], 1);
    if isscalar(values)
        values = repmat(values, count, 1);
    elseif numel(values) ~= count
        error(identifier, 'Give one %s for all or one per item (%d).', noun, count);
    end
end

function tf = singleScans(samples, data)
    % True when the data is known and every excluded sample has one scan
    % in it, so that a plain list of SampleIDs says the same.
    tf = false;
    if isempty(data) || any(samples.Occurrence ~= 1)
        return
    end
    ids = string(data.SampleID);
    tf = all(arrayfun(@(id) nnz(ids == id) == 1, samples.SampleID));
end

function lines = scanLines(samples)
    % excluded = ["ID" occurrence; ...]; with the reasons as comments.
    ids = """" + replace(samples.SampleID, """", """""") + """";
    pairs = ids + " " + compose("%d", samples.Occurrence);
    reasons = regexprep(samples.Reason, '[\r\n]+', ' ');
    noted = strlength(reasons) > 0;
    single = "excluded = [" + strjoin(pairs.', "; ") + "];";
    if any(noted)
        notes = samples.SampleID(noted) + " scan " + samples.Occurrence(noted) + ": " + reasons(noted);
        single = single + "   % " + strjoin(notes.', "; ");
    end
    if numel(ids) <= 4 && strlength(single) <= 90
        lines = single;
        return
    end
    lines = "excluded = [ ...   % SampleID, scan (1, 2, ... among the rows with that ID)";
    for k = 1:numel(ids)
        entry = "    " + pairs(k);
        if noted(k)
            entry = entry + "   % " + reasons(k);
        end
        lines(end+1) = entry; %#ok<AGROW>
    end
    lines(end+1) = "    ];";
end

function lines = idLines(samples)
    % excluded = [...]; with the reasons as comments.
    ids = """" + replace(samples.SampleID, """", """""") + """";
    reasons = regexprep(samples.Reason, '[\r\n]+', ' ');
    noted = strlength(reasons) > 0;
    single = "excluded = [" + strjoin(ids.', " ") + "];";
    if any(noted)
        notes = samples.SampleID(noted) + ": " + reasons(noted);
        single = single + "   % " + strjoin(notes.', "; ");
    end
    if numel(ids) <= 6 && strlength(single) <= 90
        lines = single;
        return
    end
    lines = "excluded = [ ...";
    for k = 1:numel(ids)
        entry = "    " + ids(k);
        if noted(k)
            entry = entry + "   % " + reasons(k);
        end
        lines(end+1) = entry; %#ok<AGROW>
    end
    lines(end+1) = "    ];";
end

function lines = columnLines(ranges, source, out, data)
    % A window when the kept values are one stretch of the data's axis,
    % else a column mask.
    shown = strings(size(ranges, 1), 1);
    for k = 1:size(ranges, 1)
        shown(k) = literal(ranges(k, 1)) + "-" + literal(ranges(k, 2));
    end
    if ~isempty(data)
        axisValues = data.Axis;
        keep = keepMask(ranges, axisValues);
        low = min(axisValues(keep));
        high = max(axisValues(keep));
        if isequal(keep, axisValues >= low & axisValues <= high)
            lines = out + " = " + source + ".window(" + literal(low) + ", " + literal(high) + ...
                ");   % cut " + strjoin(shown.', ", ");
            return
        end
    end
    tests = "(" + source + ".Axis >= " + literal(ranges(:, 1)) + " & " + source + ...
        ".Axis <= " + literal(ranges(:, 2)) + ")";
    if isscalar(tests)
        lines = "cut = " + tests + ";";
    else
        lines = ["cut = " + tests(1) + " | ...", "    " + tests(2:end-1).' + " | ...", ...
            "    " + tests(end) + ";"];
    end
    lines(end+1) = out + " = " + source + ".select(':', ~cut);   % cut " + strjoin(shown.', ", ");
end

function text = literal(value)
    % Shortest decimal text that reads back as exactly VALUE.
    text = strings(size(value));
    for k = 1:numel(value)
        for digits = 6:17
            candidate = string(sprintf('%.*g', digits, value(k)));
            if str2double(candidate) == value(k)
                break
            end
        end
        text(k) = candidate;
    end
end
