function result = alignMeasurements(scans, samples, window, options)
    %alignMeasurements - Match samples to the scans that represent them, with lag and window
    %   R = patworks.monitoring.alignMeasurements(SCANS, SAMPLES, WINDOW)
    %   finds, for every sample (an offline assay or a grab sample), the
    %   scans of the same run whose time lies in a window of width WINDOW
    %   around the sample time corrected for the transport lag, and returns
    %   their identities and weights. Use it to pair spectra or predictions
    %   with reference values, and with Causal=true to see which reference
    %   values were already known when a prediction was made.
    %
    %   Sign and boundaries: Lag is the transport time from the sensor to
    %   the sampling point. A sample taken at SampleTime matches the sensor
    %   time CorrectedTime = SampleTime - Lag, and the window is
    %   [CorrectedTime - WINDOW/2, CorrectedTime + WINDOW/2): the start is
    %   included, the end excluded. With Lag = 35 s and WINDOW = 10 s a
    %   sample at 100 s uses the scans in [60, 70) s.
    %
    %   Inputs:
    %       SCANS   - table, one row per scan: RunID, ScanID, ScanTime;
    %                 optional ExposureStart and ExposureEnd (a scan is then
    %                 the interval [start, end)), Sequence (acquisition
    %                 counter; times must increase with it) and Excluded
    %                 (logical; such scans are audited but never used)
    %       SAMPLES - table, one row per sample: RunID, SampleID, SampleTime;
    %                 optional AvailableTime (when the result was known),
    %                 Role ("calibration" or "evaluation") and Value; other
    %                 columns are kept
    %       WINDOW  - window width: positive number (in TimeUnit) or duration
    %   All times use one clock: numbers (in TimeUnit), durations or
    %   datetimes. A sample only matches scans of its own RunID.
    %
    %   Options:
    %       Lag             - transport time from sensor to sampling point,
    %                         number in TimeUnit or duration; negative when
    %                         the sensor is downstream (default 0)
    %       TimeUnit        - unit of numeric times, Lag and WINDOW:
    %                         "seconds" (default), "minutes" or "hours"
    %       Aggregation     - "mean" (default): equal weights 1/n for the n
    %                         contributing scans; "overlap": weight
    %                         proportional to the overlap of each exposure
    %                         with the window (needs exposure columns)
    %       MinScans        - contributing scans needed for adequate
    %                         support (default 1)
    %       MinCoverage     - fraction of the window that the exposures must
    %                         cover for adequate support, 0 to 1 (default 0;
    %                         above 0 it needs exposure columns)
    %       Causal          - true adds UsableFrom and UpdateStatus to Matched
    %                         and the Availability table; needs AvailableTime
    %                         (default false)
    %       PredictionTimes - with Causal=true, table with RunID and Time of
    %                         the predictions to report in Availability
    %                         (default table(): every scan)
    %       Values          - one numeric row per scan (spectra or
    %                         predictions); R.Averaged is their weighted mean
    %                         per sample ([] = none)
    %
    %   Result (struct):
    %       Matched      - one row per sample, in input order: its columns,
    %                      CorrectedTime, WindowStart, WindowEnd, NumScans,
    %                      Coverage, Adequate, Status ("matched",
    %                      "inadequate support" or "unmatched"), Reason; with
    %                      Causal=true also UsableFrom and UpdateStatus
    %       Audit        - one row per sample and candidate scan (one row with
    %                      a missing ScanID for a sample without candidates):
    %                      RunID, SampleID, ScanID, ScanRow, Included, Weight,
    %                      Overlap, ScanTime, ExposureStart, ExposureEnd,
    %                      SampleTime, CorrectedTime, WindowStart, WindowEnd,
    %                      Lag, Coverage, Note
    %       Weights      - sparse samples-by-scans weight matrix
    %       Averaged     - weighted mean of Values per sample (NaN rows when
    %                      unmatched; [] without Values)
    %       Availability - with Causal=true, one row per prediction time:
    %                      RunID, ScanID, Time, NumAvailable,
    %                      AvailableSampleIDs, NumPending, PendingSampleIDs
    %                      (taken but not usable yet; unmatched samples and
    %                      those with inadequate support are never pending),
    %                      LatestSampleID and LatestValue (with a numeric
    %                      Value column)
    %       Settings     - Lag, Window, TimeUnit, Aggregation, MinScans,
    %                      MinCoverage, Causal, Clock and Boundary
    %
    %   Notes:
    %       Without exposure columns a scan belongs when its ScanTime is in
    %       the window; with them, when its exposure overlaps the window by a
    %       positive length. Coverage is the covered fraction of the window
    %       (NaN without exposures). A sample with fewer than MinScans scans,
    %       coverage below MinCoverage, or a window reaching beyond the
    %       run's first or last scan is kept with Adequate = false. Duplicate
    %       scan times in a run are an error, and so are times that do not
    %       increase with Sequence. A calibration sample is usable by a
    %       prediction at time t only when UsableFrom < t (strictly earlier),
    %       with UsableFrom = max(AvailableTime, end of its last contributing
    %       scan); an equal-time result first affects a later prediction, as
    %       in replayReferenceRun. Averaging is linear: averaged
    %       spectra and averaged predictions differ after nonlinear steps.
    %       Design: docs/design/MEASUREMENT_ALIGNMENT.md. Guide:
    %       docs/MONITORING.md.
    %
    %   Example:
    %       scans = table(repmat("run1", 21, 1), "s" + (1:21).', (50:2:90).', VariableNames=["RunID" "ScanID" "ScanTime"]);
    %       samples = table("run1", "a1", 100, 180, 4.2, VariableNames=["RunID" "SampleID" "SampleTime" "AvailableTime" "Value"]);
    %       when = table(["run1"; "run1"; "run1"], [120; 180; 190], VariableNames=["RunID" "Time"]);
    %       R = patworks.monitoring.alignMeasurements(scans, samples, 10, Lag=35, Causal=true, PredictionTimes=when);
    %       disp(R.Matched(:, ["SampleID" "WindowStart" "WindowEnd" "NumScans" "Status"]))
    %       disp(R.Audit.ScanID.')      % scans at 60, 62, ..., 68 s; 70 s is outside
    %       disp(R.Availability(:, ["Time" "NumAvailable" "NumPending"]))
    %
    %   See also patworks.monitoring.replayReferenceRun,
    %   patworks.monitoring.traceRunPrediction, patworks.monitoring.movingBlockSD
    arguments
        scans table
        samples table
        window
        options.Lag = 0
        options.TimeUnit (1,1) string {mustBeMember(options.TimeUnit, ...
            ["seconds", "minutes", "hours"])} = "seconds"
        options.Aggregation (1,1) string {mustBeMember(options.Aggregation, ...
            ["mean", "overlap"])} = "mean"
        options.MinScans (1,1) double {mustBeReal, mustBeFinite, mustBeInteger, ...
            mustBePositive} = 1
        options.MinCoverage (1,1) double {mustBeReal, mustBeFinite, mustBeNonnegative, ...
            mustBeLessThanOrEqual(options.MinCoverage, 1)} = 0
        options.Causal (1,1) {mustBeA(options.Causal, 'logical')} = false
        options.PredictionTimes table = table()
        options.Values {mustBeNumeric, mustBeReal} = []
    end

    % --- Columns, clock and units -------------------------------------
    requireColumns(scans, ["RunID", "ScanID", "ScanTime"], "scans");
    requireColumns(samples, ["RunID", "SampleID", "SampleTime"], "samples");
    nScan = height(scans);
    nSample = height(samples);
    if nScan == 0
        error('patworks:monitoring:AlignClock', 'Supply at least one scan.');
    end
    scanNames = string(scans.Properties.VariableNames);
    sampleNames = string(samples.Properties.VariableNames);
    hasStart = any(scanNames == "ExposureStart");
    hasEnd = any(scanNames == "ExposureEnd");
    if hasStart ~= hasEnd
        error('patworks:monitoring:AlignExposure', ...
            'Give both ExposureStart and ExposureEnd, or neither.');
    end
    hasExposure = hasStart;
    if options.Aggregation == "overlap" && ~hasExposure
        error('patworks:monitoring:AlignExposure', ...
            'Aggregation="overlap" needs ExposureStart and ExposureEnd columns in the scans.');
    end
    if options.MinCoverage > 0 && ~hasExposure
        error('patworks:monitoring:AlignExposure', ...
            'MinCoverage above 0 needs ExposureStart and ExposureEnd columns in the scans.');
    end
    hasAvailable = any(sampleNames == "AvailableTime");
    if options.Causal && ~hasAvailable
        error('patworks:monitoring:AlignColumns', ...
            'Causal=true needs an AvailableTime column in the samples.');
    end
    hasPredictionTimes = width(options.PredictionTimes) > 0;
    if hasPredictionTimes && ~options.Causal
        error('patworks:monitoring:AlignCausal', 'PredictionTimes needs Causal=true.');
    end
    reserved = ["CorrectedTime", "WindowStart", "WindowEnd", "NumScans", "Coverage", ...
        "Adequate", "Status", "Reason", "UsableFrom", "UpdateStatus"];
    clash = intersect(reserved, sampleNames);
    if ~isempty(clash)
        error('patworks:monitoring:AlignColumns', ...
            'The samples table already has output column(s): %s.', strjoin(clash, ', '));
    end

    unit = secondsPerUnit(options.TimeUnit);
    clockType = clockKind(scans.ScanTime);
    origin = [];
    if clockType == "datetime"
        origin = scans.ScanTime(1);
    end
    if clockType == "numeric"
        perUnit = 1;        % internal times are numbers in TimeUnit
    else
        perUnit = unit;     % internal times are seconds
    end
    lag = spanValue(options.Lag, "Lag", unit, perUnit, false);
    windowWidth = spanValue(window, "The window", unit, perUnit, true);

    % --- Scans: identities and time integrity --------------------------
    scanRun = identifiers(scans.RunID, nScan, "RunID");
    scanID = identifiers(scans.ScanID, nScan, "ScanID");
    requireUnique(scanRun, scanID, "ScanID");
    scanT = toInternal(scans.ScanTime, clockType, origin, "ScanTime");
    if any(~isfinite(scanT))
        error('patworks:monitoring:AlignClock', 'Every ScanTime must be present and finite.');
    end
    if hasExposure
        startT = toInternal(scans.ExposureStart, clockType, origin, "ExposureStart");
        endT = toInternal(scans.ExposureEnd, clockType, origin, "ExposureEnd");
        if any(~isfinite(startT) | ~isfinite(endT)) || any(endT <= startT)
            error('patworks:monitoring:AlignExposure', ...
                'Every exposure needs finite times with ExposureEnd after ExposureStart.');
        end
    else
        startT = scanT;
        endT = scanT;
    end
    excluded = false(nScan, 1);
    if any(scanNames == "Excluded")
        excluded = scans.Excluded;
        if ~islogical(excluded) || ~iscolumn(excluded)
            error('patworks:monitoring:AlignColumns', 'Excluded must be a logical column.');
        end
    end
    hasSequence = any(scanNames == "Sequence");
    if hasSequence
        sequence = scans.Sequence;
        if ~isnumeric(sequence) || ~isreal(sequence) || ~iscolumn(sequence) || ...
                any(~isfinite(sequence))
            error('patworks:monitoring:AlignID', 'Sequence must be a finite numeric column.');
        end
        sequence = double(sequence);
    end
    [runs, ~, runOfScan] = unique(scanRun);
    for r = 1:numel(runs)
        rows = find(runOfScan == r);
        sorted = sort(scanT(rows));
        tie = find(diff(sorted) == 0, 1);
        if ~isempty(tie)
            error('patworks:monitoring:AlignDuplicateTime', ...
                'Run %s has two scans with the same ScanTime.', runs(r));
        end
        if hasSequence
            if numel(unique(sequence(rows))) ~= numel(rows)
                error('patworks:monitoring:AlignID', ...
                    'Sequence must be unique within run %s.', runs(r));
            end
            [~, order] = sort(sequence(rows));
            if any(diff(scanT(rows(order))) <= 0)
                error('patworks:monitoring:AlignReversedClock', ...
                    'In run %s ScanTime does not increase with Sequence (reversed clock).', runs(r));
            end
        end
    end
    runStart = accumarray(runOfScan, startT, [numel(runs) 1], @min);
    runEnd = accumarray(runOfScan, endT, [numel(runs) 1], @max);

    values = options.Values;
    hasValues = ~isempty(values);
    if hasValues && (~ismatrix(values) || size(values, 1) ~= nScan)
        error('patworks:monitoring:AlignValues', 'Values must have one row per scan (%d rows).', nScan);
    end

    % --- Samples ---------------------------------------------------------
    sampleRun = identifiers(samples.RunID, nSample, "RunID");
    sampleID = identifiers(samples.SampleID, nSample, "SampleID");
    requireUnique(sampleRun, sampleID, "SampleID");
    sampleT = toInternal(samples.SampleTime, clockType, origin, "SampleTime");
    if any(isinf(sampleT))
        error('patworks:monitoring:AlignClock', 'SampleTime must be finite or missing.');
    end
    availT = nan(nSample, 1);
    if hasAvailable
        availT = toInternal(samples.AvailableTime, clockType, origin, "AvailableTime");
        if any(isinf(availT)) || any(availT < sampleT)
            error('patworks:monitoring:AlignClock', ...
                'AvailableTime must be finite or missing, and not before SampleTime.');
        end
    end
    role = repmat("calibration", nSample, 1);
    if any(sampleNames == "Role")
        role = string(samples.Role);
        if ~iscolumn(role) && nSample > 0 || any(~ismember(role, ["calibration", "evaluation"]))
            error('patworks:monitoring:AlignRole', ...
                'Role must be "calibration" or "evaluation" for every sample.');
        end
    end
    hasValue = any(sampleNames == "Value") && isnumeric(samples.Value) && ...
        size(samples.Value, 2) == 1;

    % --- Match each sample -------------------------------------------------
    corrected = sampleT - lag;
    windowStart = corrected - windowWidth / 2;
    windowEnd = corrected + windowWidth / 2;
    numScans = zeros(nSample, 1);
    coverage = nan(nSample, 1);
    adequate = false(nSample, 1);
    status = strings(nSample, 1);
    reason = strings(nSample, 1);
    lastEnd = nan(nSample, 1);
    audit = cell(nSample, 1);
    weightRows = cell(nSample, 1);
    averaged = [];
    if hasValues
        averaged = nan(nSample, size(values, 2));
    end
    for i = 1:nSample
        a = windowStart(i);
        b = windowEnd(i);
        runRow = find(runs == sampleRun(i), 1);
        if isnan(sampleT(i))
            [status(i), reason(i)] = deal("unmatched", "missing sample time");
            audit{i} = [i NaN 0 NaN NaN];
            continue
        elseif isempty(runRow)
            [status(i), reason(i)] = deal("unmatched", "run has no scans");
            audit{i} = [i NaN 0 NaN NaN];
            continue
        end
        inRun = find(runOfScan == runRow);
        if hasExposure
            overlap = min(endT(inRun), b) - max(startT(inRun), a);
            member = overlap > 0;
        else
            overlap = nan(numel(inRun), 1);
            member = scanT(inRun) >= a & scanT(inRun) < b;
        end
        candidates = inRun(member);
        overlap = overlap(member);
        [~, order] = sort(scanT(candidates));
        candidates = candidates(order);
        overlap = overlap(order);
        use = ~excluded(candidates);
        rows = candidates(use);
        n = numel(rows);
        weight = zeros(numel(candidates), 1);
        if n > 0
            if options.Aggregation == "overlap"
                weight(use) = overlap(use) / sum(overlap(use));
            else
                weight(use) = 1 / n;
            end
        end
        if hasExposure
            coverage(i) = coveredLength(max(startT(rows), a), min(endT(rows), b)) / windowWidth;
        end
        numScans(i) = n;
        if isempty(candidates)
            audit{i} = [i NaN 0 NaN NaN];
        else
            audit{i} = [repmat(i, numel(candidates), 1), candidates, double(use), weight, overlap];
        end
        if n == 0
            status(i) = "unmatched";
            if ~isempty(candidates)
                reason(i) = "only excluded scans in window";
            elseif b <= runStart(runRow)
                reason(i) = "window before the run's scans";
            elseif a > runEnd(runRow) || (hasExposure && a >= runEnd(runRow))
                reason(i) = "window after the run's scans";
            else
                reason(i) = "no scans in window (gap)";
            end
            continue
        end
        problems = strings(1, 0);
        if n < options.MinScans
            problems(end + 1) = "fewer scans than MinScans"; %#ok<AGROW>
        end
        if hasExposure && coverage(i) < options.MinCoverage
            problems(end + 1) = "coverage below MinCoverage"; %#ok<AGROW>
        end
        if a < runStart(runRow) || b > runEnd(runRow)
            problems(end + 1) = "window extends beyond the run's scans"; %#ok<AGROW>
        end
        adequate(i) = isempty(problems);
        if adequate(i)
            status(i) = "matched";
        else
            status(i) = "inadequate support";
            reason(i) = strjoin(problems, "; ");
        end
        lastEnd(i) = max(endT(rows));
        weightRows{i} = [repmat(i, n, 1), rows, weight(use)];
        if hasValues
            averaged(i, :) = weight(use).' * double(values(rows, :));
        end
    end

    % --- Matched table -----------------------------------------------------
    matched = samples;
    matched.CorrectedTime = fromInternal(corrected, clockType, origin);
    matched.WindowStart = fromInternal(windowStart, clockType, origin);
    matched.WindowEnd = fromInternal(windowEnd, clockType, origin);
    matched.NumScans = numScans;
    matched.Coverage = coverage;
    matched.Adequate = adequate;
    matched.Status = status;
    matched.Reason = reason;

    % --- Audit table ---------------------------------------------------------
    entries = vertcat(audit{:});
    if isempty(entries)
        entries = zeros(0, 5);
    end
    owner = entries(:, 1);
    scanRow = entries(:, 2);
    known = ~isnan(scanRow);
    auditScanID = strings(numel(scanRow), 1);
    auditScanID(:) = missing;
    auditScanID(known) = scanID(scanRow(known));
    [auditScanT, auditStart, auditEnd] = deal(nan(numel(scanRow), 1));
    auditScanT(known) = scanT(scanRow(known));
    auditStart(known) = startT(scanRow(known));
    auditEnd(known) = endT(scanRow(known));
    note = strings(numel(scanRow), 1);
    note(known & entries(:, 3) == 1) = "contributes";
    note(known & entries(:, 3) == 0) = "excluded scan";
    note(~known) = reason(owner(~known));
    auditTable = table(sampleRun(owner), sampleID(owner), auditScanID, scanRow, ...
        entries(:, 3) == 1, entries(:, 4), entries(:, 5) / perUnit, ...
        fromInternal(auditScanT, clockType, origin), ...
        'VariableNames', {'RunID', 'SampleID', 'ScanID', 'ScanRow', 'Included', ...
        'Weight', 'Overlap', 'ScanTime'});
    if hasExposure
        auditTable.ExposureStart = fromInternal(auditStart, clockType, origin);
        auditTable.ExposureEnd = fromInternal(auditEnd, clockType, origin);
    end
    auditTable.SampleTime = fromInternal(sampleT(owner), clockType, origin);
    auditTable.CorrectedTime = fromInternal(corrected(owner), clockType, origin);
    auditTable.WindowStart = fromInternal(windowStart(owner), clockType, origin);
    auditTable.WindowEnd = fromInternal(windowEnd(owner), clockType, origin);
    auditTable.Lag = repmat(lag / perUnit, numel(owner), 1);
    auditTable.Coverage = coverage(owner);
    auditTable.Note = note;

    pairs = vertcat(weightRows{:});
    if isempty(pairs)
        pairs = zeros(0, 3);
    end
    weights = sparse(pairs(:, 1), pairs(:, 2), pairs(:, 3), nSample, nScan);

    % --- Causal availability -----------------------------------------------
    availability = table();
    if options.Causal
        usable = nan(nSample, 1);
        updateStatus = strings(nSample, 1);
        for i = 1:nSample
            if status(i) == "unmatched"
                updateStatus(i) = "unmatched";
            elseif ~adequate(i)
                updateStatus(i) = "inadequate support";
            elseif role(i) == "evaluation"
                updateStatus(i) = "evaluation only";
            elseif isnan(availT(i))
                updateStatus(i) = "unknown availability";
            else
                usable(i) = max(availT(i), lastEnd(i));
                updateStatus(i) = "usable";
            end
        end
        matched.UsableFrom = fromInternal(usable, clockType, origin);
        matched.UpdateStatus = updateStatus;
        if hasPredictionTimes
            [predRun, predScan, predT] = predictionTimes(options.PredictionTimes, clockType, origin);
        else
            [~, order] = sortrows(table(scanRun, scanT));
            predRun = scanRun(order);
            predScan = scanID(order);
            predT = scanT(order);
        end
        sampleValue = [];
        if hasValue
            sampleValue = double(samples.Value);
        end
        neverUsable = ismember(updateStatus, ["unmatched", "inadequate support"]);
        availability = availableAt(predRun, predScan, predT, sampleRun, sampleID, ...
            sampleT, usable, role, sampleValue, clockType, origin, neverUsable);
    end

    result = struct('Matched', matched, 'Audit', auditTable, 'Weights', weights, ...
        'Averaged', averaged, 'Availability', availability, ...
        'Settings', struct('Lag', lag / perUnit, 'Window', windowWidth / perUnit, ...
        'TimeUnit', options.TimeUnit, 'Aggregation', options.Aggregation, ...
        'MinScans', options.MinScans, 'MinCoverage', options.MinCoverage, ...
        'Causal', options.Causal, 'Clock', clockType, ...
        'Boundary', "[CorrectedTime - Window/2, CorrectedTime + Window/2): start included, end excluded"));
end

function requireColumns(t, names, label)
    absent = setdiff(names, string(t.Properties.VariableNames));
    if ~isempty(absent)
        error('patworks:monitoring:AlignColumns', 'The %s table is missing column(s): %s.', ...
            label, strjoin(absent, ', '));
    end
end

function id = identifiers(value, n, name)
    % Text form of numeric, text or categorical identifiers.
    if n == 0
        id = strings(0, 1);
        return
    end
    id = patworks.internal.rowIdentifierStrings(value, n, name, 'patworks:monitoring:AlignID');
end

function requireUnique(run, id, name)
    key = run + char(31) + id;
    if numel(unique(key)) ~= numel(key)
        error('patworks:monitoring:AlignID', '%s must be unique within each run.', name);
    end
end

function factor = secondsPerUnit(unit)
    switch unit
        case "minutes"
            factor = 60;
        case "hours"
            factor = 3600;
        otherwise
            factor = 1;
    end
end

function clockType = clockKind(t)
    if isnumeric(t) && isreal(t)
        clockType = "numeric";
    elseif isduration(t)
        clockType = "duration";
    elseif isdatetime(t)
        clockType = "datetime";
    else
        error('patworks:monitoring:AlignClock', ...
            'ScanTime must be numeric, duration or datetime.');
    end
end

function v = toInternal(t, clockType, origin, name)
    % Times on the internal axis: numbers in TimeUnit, or seconds.
    if size(t, 2) ~= 1
        error('patworks:monitoring:AlignClock', '%s must be a single column.', name);
    end
    switch clockType
        case "numeric"
            ok = isnumeric(t) && isreal(t);
        case "duration"
            ok = isduration(t);
        otherwise
            ok = isdatetime(t) && isempty(t.TimeZone) == isempty(origin.TimeZone);
    end
    if ~ok
        error('patworks:monitoring:AlignClock', ...
            ['%s does not use the clock of ScanTime (%s): use numbers, durations or ' ...
            'datetimes (all with or all without a time zone) throughout.'], name, clockType);
    end
    switch clockType
        case "numeric"
            v = double(t);
        case "duration"
            v = seconds(t);
        otherwise
            v = seconds(t - origin);
    end
end

function t = fromInternal(v, clockType, origin)
    switch clockType
        case "numeric"
            t = v;
        case "duration"
            t = seconds(v);
        otherwise
            t = origin + seconds(v);
    end
end

function v = spanValue(x, name, unit, perUnit, positive)
    % Lag or window on the internal axis.
    if isduration(x) && isscalar(x)
        v = seconds(x) * perUnit / unit;
    elseif isnumeric(x) && isscalar(x) && isreal(x)
        v = double(x) * perUnit;
    else
        error('patworks:monitoring:AlignWindow', '%s must be a real number or a duration scalar.', name);
    end
    if ~isfinite(v) || (positive && v <= 0)
        if positive
            error('patworks:monitoring:AlignWindow', '%s must be positive and finite.', name);
        end
        error('patworks:monitoring:AlignWindow', '%s must be finite.', name);
    end
end

function total = coveredLength(lo, hi)
    % Length of the union of the intervals [lo, hi).
    total = 0;
    if isempty(lo)
        return
    end
    [lo, order] = sort(lo);
    hi = hi(order);
    first = lo(1);
    last = hi(1);
    for k = 2:numel(lo)
        if lo(k) > last
            total = total + (last - first);
            first = lo(k);
            last = hi(k);
        else
            last = max(last, hi(k));
        end
    end
    total = total + (last - first);
end

function [run, scan, t] = predictionTimes(p, clockType, origin)
    requireColumns(p, ["RunID", "Time"], "PredictionTimes");
    n = height(p);
    run = identifiers(p.RunID, n, "RunID");
    t = toInternal(p.Time, clockType, origin, "PredictionTimes.Time");
    if any(~isfinite(t))
        error('patworks:monitoring:AlignClock', 'Every prediction time must be present and finite.');
    end
    scan = strings(n, 1);
    scan(:) = missing;
end

function out = availableAt(predRun, predScan, predT, sampleRun, sampleID, sampleT, ...
        usable, role, sampleValue, clockType, origin, neverUsable)
    % For each prediction time: the calibration samples usable by then
    % (UsableFrom < t) and those already taken but not usable yet. Samples
    % that can never update (unmatched, inadequate support) are not pending;
    % one with unknown availability is, because its result may still come.
    m = numel(predT);
    available = cell(m, 1);
    pending = cell(m, 1);
    latest = strings(m, 1);
    latest(:) = missing;
    latestValue = nan(m, 1);
    % Sort the calibration samples once by sample time, then ID (independent
    % of the row order); a subset of the sorted list is itself sorted.
    calRows = reshape(find(role == "calibration" & ~isnan(sampleT)), [], 1);
    if ~isempty(calRows)
        [~, order] = sortrows(table(sampleT(calRows), sampleID(calRows)));
        calRows = calRows(order);
    end
    calRun = sampleRun(calRows);
    calT = sampleT(calRows);
    calID = sampleID(calRows);
    calUsable = usable(calRows);
    calNever = neverUsable(calRows);
    for k = 1:m
        inRun = calRun == predRun(k);
        isAvailable = inRun & calUsable < predT(k);   % strictly earlier, as in replayReferenceRun
        isPending = inRun & calT <= predT(k) & ~isAvailable & ~calNever;
        % A single ID indexed by false is 0-by-0; every list is a column.
        available{k} = reshape(calID(isAvailable), [], 1);
        pending{k} = reshape(calID(isPending), [], 1);
        last = find(isAvailable, 1, 'last');
        if ~isempty(last)
            latest(k) = calID(last);
            if ~isempty(sampleValue)
                latestValue(k) = sampleValue(calRows(last));
            end
        end
    end
    out = table(predRun, predScan, fromInternal(predT, clockType, origin), ...
        cellfun(@numel, available), available, cellfun(@numel, pending), pending, latest, ...
        'VariableNames', {'RunID', 'ScanID', 'Time', 'NumAvailable', 'AvailableSampleIDs', ...
        'NumPending', 'PendingSampleIDs', 'LatestSampleID'});
    if ~isempty(sampleValue)
        out.LatestValue = latestValue;
    end
end
