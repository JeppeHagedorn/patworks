classdef Curation
    %Curation - Record of manual data curation: cut axis ranges and excluded samples
    %   C = patworks.Curation() is an empty record of the decisions a
    %   chemometrician makes by hand on a data set: axis ranges to cut (the
    %   equivalent of X = X(:, 1:250)) and samples to leave out (an air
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
    %       ExcludedSamples - table with SampleID (string) and Reason
    %                         (string), in the order they were excluded
    %
    %   Methods (each returns a new Curation; value semantics):
    %       excludeRange(C, LOW, HIGH)  - cut the axis values in [LOW, HIGH]
    %                                     (either order); overlapping cuts
    %                                     merge into one range
    %       includeRange(C, LOW, HIGH)  - put the axis values in [LOW, HIGH]
    %                                     back (may split a cut in two)
    %       excludeSamples(C, IDS, Reason=R) - leave the samples IDS out; R
    %                                     is one reason for all or one per
    %                                     ID (default ""). Excluding an ID
    %                                     again replaces its reason
    %       includeSamples(C, IDS)      - take excluded samples back
    %   Use:
    %       apply(C, D)                 - the curated patworks.SpectralData
    %       keepColumns(C, AXIS)        - logical row: axis values outside
    %                                     every cut range
    %       keepRows(C, D)              - logical column: rows of D whose
    %                                     SampleID is not excluded
    %       generateCode(C, NAME, D)    - script lines that derive the same
    %                                     curated data from the variable NAME
    %
    %   Notes:
    %       Samples are named by Samples.SampleID (compared as strings, so
    %       a numeric ID 17 is "17"). Replicate scans that share a SampleID
    %       are excluded together. Ranges are in axis units and work on
    %       ascending and descending axes alike. Guide: docs/DATA.md.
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
        ExcludedSamples table = table()             % SampleID and Reason of each excluded sample
    end

    methods
        function obj = Curation()
            %Curation - An empty record: nothing cut, no sample excluded
            obj.ExcludedSamples = table(strings(0, 1), strings(0, 1), ...
                'VariableNames', {'SampleID', 'Reason'});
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
            %excludeSamples - Leave samples out, with an optional reason
            %   C = excludeSamples(C, IDS) records the samples whose
            %   SampleID is in IDS (text or numbers) as excluded.
            %   C = excludeSamples(C, IDS, Reason=R) records why: one text
            %   for all, or one per ID. Excluding an ID again replaces its
            %   reason; the order of the record is the order of exclusion.
            %
            %   See also includeSamples, keepRows
            arguments
                obj (1,1) patworks.Curation
                ids
                options.Reason {mustBeText} = ""
            end
            ids = sampleIds(ids);
            reasons = reshape(string(options.Reason), [], 1);
            if isscalar(reasons)
                reasons = repmat(reasons, numel(ids), 1);
            elseif numel(reasons) ~= numel(ids)
                error('patworks:curation:Reason', ...
                    'Give one reason for all samples or one per sample (%d).', numel(ids));
            end
            reasons(ismissing(reasons)) = "";
            [ids, first] = unique(ids, 'stable');
            reasons = reasons(first);
            record = obj.ExcludedSamples;
            for k = 1:numel(ids)
                match = record.SampleID == ids(k);
                if any(match)
                    record.Reason(match) = reasons(k);
                else
                    record(end+1, :) = {ids(k), reasons(k)}; %#ok<AGROW>
                end
            end
            obj.ExcludedSamples = record;
        end

        function obj = includeSamples(obj, ids)
            %includeSamples - Take excluded samples back
            %   C = includeSamples(C, IDS) removes the samples IDS from the
            %   excluded ones. An ID that is not excluded is an error
            %   (patworks:curation:NotExcluded).
            %
            %   See also excludeSamples
            arguments
                obj (1,1) patworks.Curation
                ids
            end
            ids = sampleIds(ids);
            unknown = setdiff(ids, obj.ExcludedSamples.SampleID, 'stable');
            if ~isempty(unknown)
                error('patworks:curation:NotExcluded', ...
                    'These samples are not excluded: %s.', strjoin(unknown.', ", "));
            end
            obj.ExcludedSamples(ismember(obj.ExcludedSamples.SampleID, ids), :) = [];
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
            %keepRows - Rows of DATA whose SampleID is not excluded (logical column)
            %   KEEP = keepRows(C, D) compares string(D.SampleID) with the
            %   excluded IDs. An excluded ID that D does not have is an
            %   error (patworks:curation:UnknownSampleID): the record does
            %   not belong to D.
            %
            %   See also apply, keepColumns
            arguments
                obj (1,1) patworks.Curation
                data (1,1) patworks.SpectralData
            end
            ids = string(data.SampleID);
            excluded = obj.ExcludedSamples.SampleID;
            unknown = setdiff(excluded, ids, 'stable');
            if ~isempty(unknown)
                error('patworks:curation:UnknownSampleID', ...
                    'The data has no sample with SampleID %s.', strjoin(unknown.', ", "));
            end
            keep = ~ismember(ids, excluded);
        end

        function out = apply(obj, data)
            %apply - The curated data: excluded samples and cut ranges removed
            %   OUT = apply(C, D) returns D without the rows whose SampleID
            %   is excluded and without the columns whose axis value lies
            %   in a cut range, using SpectralData/rows and
            %   SpectralData/select. D itself is unchanged. An unknown
            %   SampleID (patworks:curation:UnknownSampleID) or a result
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
            %   NAME with public SpectralData methods only: the excluded IDs
            %   (their reasons as comments) through rows, then the cut
            %   ranges as a column mask through select. Running them gives
            %   a result identical (isequal) to apply(C, NAME).
            %
            %   CODE = generateCode(C, NAME, D) also checks the record
            %   against D (as apply does) and, when the kept axis values
            %   are one unbroken stretch of D's axis, writes window(LOW,
            %   HIGH) instead of the mask.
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
            lines = "% Data curation: " + plural(height(samples), "sample") + " excluded, " + ...
                plural(size(ranges, 1), "axis range") + " cut";
            source = name;
            if height(samples) > 0
                lines = [lines, excludedLines(samples)];
                lines(end+1) = out + " = " + source + ".rows(~ismember(string(" + source + ...
                    ".SampleID), excluded));";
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

function lines = excludedLines(samples)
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
