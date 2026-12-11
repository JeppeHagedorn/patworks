classdef SampleSelection
    %SampleSelection - Selected rows of a window's data, keyed by Row, SampleID and Occurrence
    %   S = patworks.app.internal.SampleSelection(IDS) describes the rows
    %   of a window's data by their SampleIDs IDS (one per row, string).
    %   Occurrence numbers the scans of one SampleID in row order (1, 2,
    %   ...), as patworks.Curation names a replicate scan, so a selection
    %   stays unambiguous when replicate scans share an ID.
    %   S = SampleSelection(IDS, ROWS) also selects ROWS.
    %
    %   S = SampleSelection(IDS, ROWS, Kept=K) describes a window that
    %   works on the rows K of the original data (for example the rows a
    %   patworks.Curation keeps, find(keepRows(C, D))): IDS are the
    %   SampleIDs of the ORIGINAL data, the window's row k is original row
    %   K(k), and Occurrence and the scan labels are counted over the
    %   original rows, as patworks.Curation counts them. So a key (SampleID,
    %   Occurrence) names the same scan in every window and in the Curation,
    %   whatever was excluded: the keys a window hands on never shift.
    %
    %   Every window names a sample with the same text, label(S, ROW):
    %   "S017 · row 17", and "S017 · row 17 · scan 2" when its SampleID
    %   has several rows (in the original data). A window appends what it knows (cohort,
    %   reference, prediction).
    %
    %   Value class: each method returns the changed selection.
    %
    %   Properties (read-only):
    %       SampleIDs  - SampleID of every row (n-by-1 string)
    %       Occurrence - scan number of every row among the rows with its
    %                    SampleID (n-by-1 double)
    %       Rows       - the selected rows, sorted (column)
    %       NumRows    - n, the rows of the data
    %       OriginalRows - the original row of every row (K; 1:n without Kept)
    %
    %   Methods:
    %       select(S, ROWS)          - select ROWS (patworks:app:SampleIndex
    %                                  when a row is not 1 to n)
    %       select(S, ROWS, true)    - add ROWS to the selection
    %       toggle(S, ROW)           - take ROW out, or add it
    %       clear(S)                 - select nothing
    %       label(S, ROWS)           - "S017 · row 17 · scan 2" per row
    %       describe(S)              - the status text of the selection:
    %                                  "No sample selected", one label, or
    %                                  "3 selected: S01, S07, S09"
    %       keys(S)                  - table Row, SampleID, Occurrence of
    %                                  the selected rows
    %       rowsOf(S, IDS, OCC)      - rows of the scans IDS (Occurrence
    %                                  OCC, default 1)
    %
    %   Example:
    %       S = patworks.app.internal.SampleSelection(["A"; "B"; "B"]);
    %       S = select(S, 3);
    %       label(S, 3)      % "B · row 3 · scan 2"
    %       keys(S)          % Row 3, SampleID "B", Occurrence 2
    %
    %   See also patworks.Curation, patworks.app.Data, patworks.app.Explore

    properties (SetAccess = private)
        SampleIDs (:,1) string = strings(0, 1)
        Occurrence (:,1) double = zeros(0, 1)
        Rows (:,1) double = zeros(0, 1)
        OriginalRows (:,1) double = zeros(0, 1)
    end

    properties (Dependent, SetAccess = private)
        NumRows
    end

    properties (Access = private)
        Replicated (:,1) logical = false(0, 1)   % The SampleID has several rows
    end

    methods
        function obj = SampleSelection(sampleIDs, rows, options)
            arguments
                sampleIDs = strings(0, 1)
                rows = zeros(0, 1)
                options.Kept = []
            end
            ids = reshape(string(sampleIDs), [], 1);
            occurrence = patworks.app.internal.SampleSelection.occurrences(ids);
            [~, ~, group] = unique(ids, 'stable');
            counts = accumarray(group, 1, [max([group; 0]), 1]);
            replicated = counts(group) > 1;
            if isempty(group)
                replicated = false(0, 1);
            end
            kept = (1:numel(ids)).';
            if ~isempty(options.Kept)
                kept = options.Kept;
                if islogical(kept)
                    kept = find(kept);
                end
                kept = reshape(double(kept), [], 1);
                if any(kept < 1 | kept > numel(ids) | kept ~= round(kept))
                    error('patworks:app:SampleIndex', 'Kept must be rows 1 to %d of the original data.', numel(ids));
                end
            end
            obj.SampleIDs = ids(kept);
            obj.Occurrence = occurrence(kept);
            obj.Replicated = replicated(kept);
            obj.OriginalRows = kept;
            obj = obj.select(rows);
        end

        function count = get.NumRows(obj)
            count = numel(obj.SampleIDs);
        end

        function obj = select(obj, rows, add)
            %select - Select ROWS (add=true: add them to the selection)
            arguments
                obj
                rows {mustBeNumeric} = zeros(0, 1)
                add (1,1) logical = false
            end
            rows = reshape(double(rows), [], 1);
            obj.check(rows);
            if add
                rows = [obj.Rows; rows];
            end
            obj.Rows = unique(rows);
            obj.Rows = reshape(obj.Rows, [], 1);
        end

        function obj = toggle(obj, row)
            %toggle - Take ROW out of the selection, or add it
            arguments
                obj
                row (1,1) double
            end
            obj.check(row);
            if any(obj.Rows == row)
                obj.Rows = obj.Rows(obj.Rows ~= row);
            else
                obj.Rows = sort([obj.Rows; row]);
            end
        end

        function obj = clear(obj)
            %clear - Select nothing
            obj.Rows = zeros(0, 1);
        end

        function text = label(obj, rows)
            %label - "S017 · row 17", plus " · scan 2" when the SampleID has several rows
            arguments
                obj
                rows {mustBeNumeric} = obj.Rows
            end
            rows = reshape(double(rows), [], 1);
            obj.check(rows);
            text = obj.SampleIDs(rows) + " · row " + string(rows);
            replicated = obj.Replicated(rows);
            text(replicated) = text(replicated) + " · scan " + string(obj.Occurrence(rows(replicated)));
        end

        function text = describe(obj, rows, options)
            %describe - Status text: "No sample selected", one label, or "3 selected: S01, S07, S09"
            arguments
                obj
                rows {mustBeNumeric} = obj.Rows
                options.Noun (1,1) string = "sample"
                options.MaxNames (1,1) double {mustBePositive} = 5
            end
            rows = reshape(double(rows), [], 1);
            if isempty(rows)
                text = "No " + options.Noun + " selected";
            elseif isscalar(rows)
                text = obj.label(rows);
            else
                obj.check(rows);
                ids = obj.SampleIDs(rows);
                text = numel(rows) + " selected: " + strjoin(ids(1:min(options.MaxNames, end)).', ", ");
                if numel(rows) > options.MaxNames
                    text = text + ", …";
                end
            end
        end

        function value = keys(obj, rows)
            %keys - Table Row, SampleID, Occurrence of the selected rows (or ROWS)
            arguments
                obj
                rows {mustBeNumeric} = obj.Rows
            end
            rows = reshape(double(rows), [], 1);
            obj.check(rows);
            % "Row" is the table's default name for its row dimension: rename that first.
            value = table(rows, obj.SampleIDs(rows), obj.Occurrence(rows), ...
                'DimensionNames', {'Sample', 'Variables'}, ...
                'VariableNames', {'Row', 'SampleID', 'Occurrence'});
        end

        function rows = rowsOf(obj, ids, occurrence)
            %rowsOf - Rows of the scans IDS with Occurrence OCCURRENCE (default 1; NaN: every scan)
            arguments
                obj
                ids string
                occurrence double = 1
            end
            ids = reshape(ids, [], 1);
            if isscalar(occurrence)
                occurrence = repmat(occurrence, numel(ids), 1);
            end
            rows = zeros(0, 1);
            for k = 1:numel(ids)
                match = obj.SampleIDs == ids(k);
                if ~isnan(occurrence(k))
                    match = match & obj.Occurrence == occurrence(k);
                end
                rows = [rows; find(match)]; %#ok<AGROW>
            end
        end
    end

    methods (Static)
        function obj = fromCuration(sampleIDs, curation)
            %fromCuration - Keys of curated rows, counted over the original data
            %   S = SampleSelection.fromCuration(IDS, C) describes the rows
            %   of a window given apply(C, D) (not D): IDS are the SampleIDs
            %   of those curated rows. The scans C excludes are put back,
            %   by their SampleID and Occurrence, in front of the kept scan
            %   that follows them, so Occurrence and the scan labels count
            %   over the original data as with Kept= (the original row
            %   order between different SampleIDs is not needed for that).
            %   OriginalRows are then positions in that rebuilt list.
            arguments
                sampleIDs
                curation (1,1) patworks.Curation
            end
            ids = reshape(string(sampleIDs), [], 1);
            excluded = curation.ExcludedSamples;
            excludedIDs = reshape(string(excluded.SampleID), [], 1);
            excludedScans = reshape(double(excluded.Occurrence), [], 1);
            [names, ~, group] = unique(ids, 'stable');
            emitted = zeros(numel(names), 1);   % scans of each ID listed so far
            rebuilt = strings(0, 1);
            kept = zeros(numel(ids), 1);
            for r = 1:numel(ids)
                g = group(r);
                gone = excludedScans(excludedIDs == names(g));
                while any(gone == emitted(g) + 1)
                    rebuilt(end+1, 1) = names(g); %#ok<AGROW>
                    emitted(g) = emitted(g) + 1;
                end
                rebuilt(end+1, 1) = names(g); %#ok<AGROW>
                emitted(g) = emitted(g) + 1;
                kept(r) = numel(rebuilt);
            end
            % Excluded scans after the last kept one still make the ID replicated.
            for g = 1:numel(names)
                gone = excludedScans(excludedIDs == names(g));
                extra = nnz(gone > emitted(g));
                rebuilt = [rebuilt; repmat(names(g), extra, 1)]; %#ok<AGROW>
            end
            obj = patworks.app.internal.SampleSelection(rebuilt, zeros(0, 1), Kept=kept);
        end

        function occurrence = occurrences(sampleIDs)
            %occurrences - Scan number of every row among the rows with its SampleID (1, 2, ...)
            sampleIDs = reshape(string(sampleIDs), [], 1);
            [~, ~, group] = unique(sampleIDs, 'stable');
            occurrence = zeros(numel(group), 1);
            counts = zeros(max([group; 0]), 1);
            for k = 1:numel(group)
                counts(group(k)) = counts(group(k)) + 1;
                occurrence(k) = counts(group(k));
            end
        end
    end

    methods (Access = private)
        function check(obj, rows)
            if any(~isfinite(rows) | rows ~= round(rows) | rows < 1 | rows > obj.NumRows)
                error('patworks:app:SampleIndex', 'Samples are rows 1 to %d.', obj.NumRows);
            end
        end
    end
end
