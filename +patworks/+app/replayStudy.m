function report = replayStudy(folder, options)
    %replayStudy - Run an exported study again and check it against its manifest
    %   R = patworks.app.replayStudy(FOLDER) reads the study that
    %   exportStudy(WS, FOLDER) wrote, runs its script study.m on the data
    %   copy (data/original.mat) and checks, in this order, that
    %       - the data is the data the study was made from: the number of
    %         rows and the spectra row by row (patworks:app:StudySourceRows),
    %         the number of columns and the axis values
    %         (patworks:app:StudyAxis), the SampleIDs and roles
    %         (patworks:app:StudySamples) and the responses or class labels
    %         (patworks:app:StudyResponse), by their SHA-256 fingerprints
    %       - study.m is the script that was exported
    %         (patworks:app:StudyScript, also when it fails to run)
    %       - the splits it makes are the recorded split memberships:
    %         training, validation and gap rows of every fold, in order
    %         (patworks:app:StudySplits)
    %       - its fitted model, and the fitted model kept in study.mat,
    %         predict the reference rows as recorded
    %         (patworks:app:StudyPrediction)
    %       - its cross-validation gives the recorded score and fold scores
    %         (patworks:app:StudyScore)
    %       - every other file of the bundle has its recorded SHA-256
    %         (patworks:app:StudyFileChanged)
    %   Numbers agree when |replayed - recorded| <= 1e-8 * max(1,
    %   |recorded|) (the Tolerance of the manifest). The first mismatch
    %   stops the replay with its error, which says what differs and how to
    %   recover. Stages that were stale or empty at export are not checked
    %   ("skipped"). The replay never writes into FOLDER, so a failed
    %   replay leaves the study as it was. Every path is read relative to
    %   FOLDER: a moved or copied study replays the same.
    %
    %   A source file recorded at export (Sources=) that is found at its
    %   location with another SHA-256 gives the warning
    %   patworks:app:StudySourceChanged; the fingerprints of the data
    %   decide. A folder without a complete manifest is
    %   patworks:app:StudyNotFound, one from a newer PATworks
    %   patworks:app:StudyFormat.
    %
    %   R is a struct:
    %       Folder      - FOLDER
    %       Manifest    - manifest.json, decoded
    %       Variables   - what the script made: curated, cal, y, splits,
    %                     recipe, selector, model, fitted, cv, pca,
    %                     pcaFitted, t2, q, exploreSamples ([] if not made)
    %       Predictions - the replayed predictions of the reference rows
    %       Score       - the replayed CV score (NaN without a CV)
    %       Checks      - table: Check, Status ("passed", "skipped",
    %                     "missing" or "changed") and Detail
    %
    %   Options:
    %       Data - the patworks.SpectralData to replay on; needed when the
    %              study keeps no copy (exported with CopyData=false), and
    %              used instead of the copy when given (default: the copy)
    %
    %   Trust: replaying runs the bundled study.m like any MATLAB script.
    %   The SHA-256 checks detect accidental changes, not deliberate ones
    %   (whoever edits study.m can also edit manifest.json), so replay only
    %   studies from a source you trust, as you would run their code.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       ws = useDefaultSplits(patworks.app.WorkflowState(d));
    %       model = patworks.Pipeline({patworks.preprocessing.SNV(), patworks.regression.PLS(NumComponents=3)});
    %       cal = ws.Calibration;
    %       y = responses(ws);
    %       cv = patworks.modelSelection.crossValidate(model, cal, y, Splits=ws.Splits, NJobs=1);
    %       ws = setModel(ws, model, Fitted=fit(model, cal, y), CV=cv);
    %       folder = exportStudy(ws, tempname);
    %       r = patworks.app.replayStudy(folder);
    %       disp(r.Checks)
    %       rmdir(folder, "s");
    %
    %   See also patworks.app.WorkflowState/exportStudy,
    %       patworks.app.WorkflowState/generateCode
    arguments
        folder {mustBeTextScalar, mustBeNonzeroLengthText}
        options.Data {mustBeScalarOrEmpty} = []
    end
    folder = string(folder);
    manifest = readManifest(folder);
    checks = struct('Check', strings(0, 1), 'Status', strings(0, 1), 'Detail', strings(0, 1));
    name = string(manifest.DataName);
    task = string(manifest.Task);
    stages = entries(manifest.Stages);
    stageStatus = containers.Map('KeyType', 'char', 'ValueType', 'char');
    for k = 1:numel(stages)
        stageStatus(char(stages{k}.Stage)) = char(stages{k}.Status);
    end
    isDone = @(stage) isKey(stageStatus, stage) && strcmp(stageStatus(stage), 'done');

    % ---- the data ---------------------------------------------------------
    if ~isempty(options.Data)
        if ~isa(options.Data, 'patworks.SpectralData')
            error('patworks:app:StudyData', 'Data must be a patworks.SpectralData.');
        end
        data = options.Data;
        checks = addCheck(checks, "data", "passed", "given as Data=");
    elseif string(manifest.Data.Mode) == "copy"
        file = fullfile(folder, "data", "original.mat");
        if ~isfile(file)
            changed(sprintf('The data copy data/original.mat of the study is missing.'));
        end
        listed = whos('-file', char(file));
        if ~any(strcmp({listed.name}, char(name)))
            changed(sprintf('data/original.mat holds no variable %s.', name));
        end
        contents = load(char(file), char(name));
        data = contents.(name);
        if ~(isa(data, 'patworks.SpectralData') && isscalar(data))
            changed(sprintf('The variable %s of data/original.mat is not a patworks.SpectralData.', name));
        end
        checks = addCheck(checks, "data", "passed", "the copy data/original.mat");
    else
        error('patworks:app:StudyNeedsData', ['The study at %s keeps no copy of its data (exported with ' ...
            'CopyData=false): load the data it was made from (see manifest.json, Data.Sources) and ' ...
            'replay with patworks.app.replayStudy(folder, Data=d).'], folder);
    end
    checks = checkSources(checks, manifest);
    checks = checkData(checks, folder, manifest, data, task);

    % ---- the script -------------------------------------------------------
    scriptFile = fullfile(folder, "study.m");
    recorded = fileEntry(manifest, "study.m");
    if ~isfile(scriptFile) || isempty(recorded) || ...
            patworks.internal.handoffFileHash(scriptFile) ~= string(recorded.SHA256)
        error('patworks:app:StudyScript', ['study.m is not the script that was exported (it is missing ' ...
            'or its SHA-256 differs from manifest.json): it was edited after export. %s'], bundleRecovery());
    end
    checks = addCheck(checks, "script", "passed", "study.m as exported");
    code = strjoin(reshape(readlines(scriptFile, Encoding="UTF-8"), 1, []), newline);
    try
        variables = runStudyScript(code, name, data);
    catch cause
        error('patworks:app:StudyScript', ['study.m fails on this data: %s\nCheck that the PATworks ' ...
            'version (%s now, %s at export) can run it, or export the workflow again.'], ...
            cause.message, patworks.version, string(manifest.PATworks));
    end

    % ---- splits -----------------------------------------------------------
    folds = [];
    if isfield(manifest, 'Splits') && isstruct(manifest.Splits) && isfield(manifest.Splits, 'Folds')
        folds = entries(manifest.Splits.Folds);
    end
    if isDone('splits') && ~isempty(folds)
        checkSplits(variables.splits, folds);
        checks = addCheck(checks, "splits", "passed", numel(folds) + " folds: training, validation and gap rows");
    else
        checks = addCheck(checks, "splits", "skipped", "no current splits at export");
    end

    % ---- reference predictions --------------------------------------------
    tolerance = manifest.Tolerance;
    predictions = [];
    reference = manifest.Reference;
    if isDone('model') && isstruct(reference) && isfield(reference, 'Rows') && ~isempty(reference.Rows)
        if isempty(variables.fitted)
            error('patworks:app:StudyPrediction', 'study.m made no fitted model, but the study recorded one. %s', ...
                bundleRecovery());
        end
        rows = double(reference.Rows(:));
        predictions = predict(variables.fitted, variables.cal.rows(rows));
        comparePredictions(predictions, reference, tolerance.Prediction, "the model study.m fits", manifest);
        storedFile = fullfile(folder, "study.mat");
        if ~isfile(storedFile)
            changed('The file study.mat of the study is missing.');
        end
        stored = load(char(storedFile), 'fitted');
        if ~isfield(stored, 'fitted') || isempty(stored.fitted)
            changed('study.mat holds no fitted model.');
        end
        comparePredictions(predict(stored.fitted, variables.cal.rows(rows)), reference, ...
            tolerance.Prediction, "the fitted model kept in study.mat", manifest);
        checks = addCheck(checks, "prediction", "passed", numel(rows) + " reference rows, replayed and stored model");
    else
        checks = addCheck(checks, "prediction", "skipped", "no current fitted model at export");
    end

    % ---- CV score ---------------------------------------------------------
    score = NaN;
    cvRecord = [];
    if isfield(manifest, 'CV')
        cvRecord = manifest.CV;
    end
    if isDone('model') && isstruct(cvRecord) && isfield(cvRecord, 'Score') && isequal(cvRecord.InScript, true)
        cv = variables.cv;
        if isempty(cv)
            error('patworks:app:StudyScore', 'study.m made no cross-validation, but the study recorded one. %s', ...
                bundleRecovery());
        end
        score = double(cv.Score);
        expected = numberOrNaN(cvRecord.Score);
        if ~withinTolerance(score, expected, tolerance.Score)
            error('patworks:app:StudyScore', ['The replayed CV score (%s) is %.12g; the study recorded ' ...
                '%.12g (relative tolerance %g). The data, splits and script agree, so the computation ' ...
                'differs: check the PATworks version (%s now, %s at export) and the crossValidate ' ...
                'options in manifest.json (CV.Options), or export the workflow again.'], ...
                string(cvRecord.Scoring), score, expected, tolerance.Score, patworks.version, ...
                string(manifest.PATworks));
        end
        if isfield(cvRecord, 'FoldScores') && ~isempty(cvRecord.FoldScores) && isfield(cv, 'FoldScores')
            got = double(cv.FoldScores(:));
            want = double(cvRecord.FoldScores(:));
            if numel(got) ~= numel(want) || ~all(withinTolerance(got, want, tolerance.Score))
                error('patworks:app:StudyScore', ['The replayed fold scores differ from those the ' ...
                    'study recorded (CV.FoldScores in manifest.json). Check the PATworks version ' ...
                    '(%s now, %s at export), or export the workflow again.'], patworks.version, ...
                    string(manifest.PATworks));
            end
        end
        checks = addCheck(checks, "score", "passed", sprintf('%s %.12g', string(cvRecord.Scoring), score));
    else
        checks = addCheck(checks, "score", "skipped", "no cross-validation written in study.m at export");
    end

    % ---- the other files --------------------------------------------------
    files = entries(manifest.Files);
    for k = 1:numel(files)
        relative = string(files{k}.Path);
        if any(relative == ["study.m" "data/original.mat"])
            continue   % checked above (the data by its fingerprints)
        end
        target = fullfile(folder, replace(relative, "/", filesep));
        if ~isfile(target)
            changed(sprintf('The file %s of the study is missing.', relative));
        end
        if patworks.internal.handoffFileHash(target) ~= string(files{k}.SHA256)
            changed(sprintf('The file %s differs from the one exported (SHA-256 in manifest.json).', relative));
        end
    end
    checks = addCheck(checks, "files", "passed", numel(files) + " files as exported");

    report = struct();
    report.Folder = folder;
    report.Manifest = manifest;
    report.Variables = variables;
    report.Predictions = predictions;
    report.Score = score;
    report.Checks = table(checks.Check, checks.Status, checks.Detail, ...
        'VariableNames', {'Check', 'Status', 'Detail'});
end

function manifest = readManifest(folder)
    file = fullfile(folder, "manifest.json");
    if ~isfile(file)
        error('patworks:app:StudyNotFound', ['%s holds no manifest.json: it is not an exported study, or ' ...
            'its export did not finish (the manifest is written last).'], folder);
    end
    try
        manifest = jsondecode(char(strjoin(reshape(readlines(file, Encoding="UTF-8"), 1, []), newline)));
    catch cause
        error('patworks:app:StudyNotFound', 'The manifest.json of %s cannot be read: %s', folder, cause.message);
    end
    required = {'Format', 'FormatVersion', 'Complete', 'DataName', 'Task', 'Data', 'Stages', 'Files', ...
        'Tolerance', 'Reference'};
    if ~(isstruct(manifest) && isscalar(manifest) && all(isfield(manifest, required)) && ...
            strcmp(string(manifest.Format), "patworks-study"))
        error('patworks:app:StudyNotFound', 'The manifest.json of %s is not that of an exported study.', folder);
    end
    if double(manifest.FormatVersion) > 1
        error('patworks:app:StudyFormat', ['The study was exported by a newer PATworks (study format %d, ' ...
            'PATworks %s): replay it with that version.'], manifest.FormatVersion, string(manifest.PATworks));
    end
    if ~isequal(manifest.Complete, true)
        error('patworks:app:StudyNotFound', 'The manifest.json of %s does not mark the study complete.', folder);
    end
end

function checks = checkSources(checks, manifest)
    % Source files recorded at export: compared where they still are.
    sources = {};
    if isfield(manifest.Data, 'Sources')
        sources = entries(manifest.Data.Sources);
    end
    for k = 1:numel(sources)
        location = string(sources{k}.Resolved);
        if ~isfile(location)
            checks = addCheck(checks, "source " + k, "missing", location + " is not at its recorded location");
            continue
        end
        if patworks.internal.handoffFileHash(location) ~= string(sources{k}.SHA256)
            warning('patworks:app:StudySourceChanged', ['The source file %s has changed since the study ' ...
                'was exported (its SHA-256 differs). The replay goes on: the fingerprints of the data ' ...
                'decide whether it is the data of the study.'], location);
            checks = addCheck(checks, "source " + k, "changed", location + ": another SHA-256 than at export");
        else
            checks = addCheck(checks, "source " + k, "passed", location);
        end
    end
end

function checks = checkData(checks, folder, manifest, data, task)
    record = manifest.Data;
    hashes = record.Hashes;
    print = patworks.app.internal.studyFingerprint(data, Rows=false, Classes=(task == "classification"));
    if print.NumSamples ~= double(record.NumSamples)
        error('patworks:app:StudySourceRows', '%s', dataMessage(sprintf(['The data has %d rows; the study was exported ' ...
            'from %d rows.'], print.NumSamples, double(record.NumSamples))));
    end
    if print.NumVariables ~= double(record.NumVariables)
        error('patworks:app:StudyAxis', '%s', dataMessage(sprintf(['The data has %d axis values (columns); the study ' ...
            'was exported from %d.'], print.NumVariables, double(record.NumVariables))));
    end
    if print.Axis ~= string(hashes.Axis)
        error('patworks:app:StudyAxis', '%s', dataMessage(axisDetail(folder, manifest, data)));
    end
    checks = addCheck(checks, "axis", "passed", print.NumVariables + " axis values");
    if print.X ~= string(hashes.X)
        rows = differingRows(folder, manifest, data, "X");
        error('patworks:app:StudySourceRows', '%s', dataMessage("The spectra differ from those the study was exported " + ...
            "from: " + rows));
    end
    checks = addCheck(checks, "spectra", "passed", print.NumSamples + " rows");
    if print.SampleID ~= string(hashes.SampleID) || print.Role ~= string(hashes.Role)
        what = "SampleIDs";
        if print.SampleID == string(hashes.SampleID)
            what = "roles (Samples.Role)";
        end
        error('patworks:app:StudySamples', '%s', dataMessage("The " + what + " differ from those the study was " + ...
            "exported from (data/rows.csv lists them)."));
    end
    checks = addCheck(checks, "samples", "passed", "SampleIDs and roles");
    if print.NumResponses ~= double(record.NumResponses) || print.Y ~= string(hashes.Y)
        if print.NumResponses ~= double(record.NumResponses)
            detail = sprintf('The data has %d response column(s); the study was exported with %d.', ...
                print.NumResponses, double(record.NumResponses));
        else
            detail = "The responses (Y) differ from those the study was exported from: " + ...
                differingRows(folder, manifest, data, "Y");
        end
        error('patworks:app:StudyResponse', '%s', dataMessage(detail));
    end
    if isfield(hashes, 'Classes') && strlength(string(hashes.Classes)) > 0 && print.Classes ~= string(hashes.Classes)
        error('patworks:app:StudyResponse', '%s', dataMessage(['The class labels differ from those the study was ' ...
            'exported from.']));
    end
    checks = addCheck(checks, "responses", "passed", print.NumResponses + " response column(s)");
end

function text = axisDetail(folder, manifest, data)
    % The first axis value that differs, from data/axis.csv.
    units = string(manifest.Data.AxisUnits);
    text = "The axis values differ from those the study was exported from";
    file = fullfile(folder, "data", "axis.csv");
    if ~recordIntact(folder, manifest, "data/axis.csv")
        text = text + " (data/axis.csv was changed too, so the value cannot be named).";
        return
    end
    lines = readlines(file, Encoding="UTF-8");
    lines = lines(2:end);
    lines = lines(strlength(lines) > 0);
    given = reshape(double(data.Axis), [], 1);
    if numel(lines) ~= numel(given)
        text = text + ".";
        return
    end
    parts = split(lines, ",", 2);
    recorded = str2double(parts(:, 2));
    first = find(~(recorded == given | (isnan(recorded) & isnan(given))), 1);
    if isempty(first)
        text = text + ".";
        return
    end
    text = sprintf('%s: axis value %d is %.17g %s, the study recorded %.17g %s.', text, first, ...
        given(first), units, recorded(first), units);
end

function text = differingRows(folder, manifest, data, part)
    % The rows whose spectra (PART "X") or responses ("Y") differ, by row.
    if ~recordIntact(folder, manifest, "data/rows.csv")
        text = "data/rows.csv was changed too, so the rows cannot be named.";
        return
    end
    lines = readlines(fullfile(folder, "data", "rows.csv"), Encoding="UTF-8");
    lines = lines(2:end);
    lines = lines(strlength(lines) > 0);
    tokens = regexp(cellstr(lines), '^(\d+),([0-9a-f]*),([0-9a-f]*),', 'tokens', 'once');
    count = numel(tokens);
    [recordedX, recordedY] = deal(strings(count, 1));
    for k = 1:count
        if numel(tokens{k}) == 3
            recordedX(k) = string(tokens{k}{2});
            recordedY(k) = string(tokens{k}{3});
        end
    end
    print = patworks.app.internal.studyFingerprint(data, Rows=true);
    if count ~= numel(print.RowX)
        text = "data/rows.csv has another number of rows, so the rows cannot be named.";
        return
    end
    if part == "X"
        rows = find(print.RowX ~= recordedX);
    else
        rows = find(print.RowY ~= recordedY);
    end
    if isempty(rows)
        text = "the row fingerprints agree, so the order or shape differs.";
        return
    end
    ids = string(data.SampleID(:));
    shown = rows(1:min(5, numel(rows)));
    parts = reshape(compose("%d", shown) + " (SampleID """ + ids(shown) + """)", 1, []);
    text = numel(rows) + " row(s) of the original data differ, row " + strjoin(parts, ", ");
    if numel(rows) > numel(shown)
        text = text + ", ...";
    end
    text = text + ".";
end

function tf = recordIntact(folder, manifest, path)
    entry = fileEntry(manifest, path);
    target = fullfile(folder, replace(path, "/", filesep));
    tf = ~isempty(entry) && isfile(target) && ...
        patworks.internal.handoffFileHash(target) == string(entry.SHA256);
end

function checkSplits(replayed, folds)
    % The splits the script made against the recorded memberships.
    if isempty(replayed) || ~isstruct(replayed)
        error('patworks:app:StudySplits', 'study.m made no splits, but the study recorded %d folds. %s', ...
            numel(folds), bundleRecovery());
    end
    if numel(replayed) ~= numel(folds)
        error('patworks:app:StudySplits', ['study.m makes %d folds; the study recorded %d (Splits.Folds ' ...
            'in manifest.json). %s'], numel(replayed), numel(folds), bundleRecovery());
    end
    sets = ["Train" "TrainIndices" "training"; "Validation" "TestIndices" "validation"; "Gap" "GapIndices" "gap"];
    for k = 1:numel(folds)
        for s = 1:size(sets, 1)
            recorded = rowColumn(folds{k}.(sets(s, 1)));
            given = zeros(0, 1);
            if isfield(replayed(k), sets(s, 2))
                given = rowColumn(replayed(k).(sets(s, 2)));
            end
            if isequal(recorded, given)
                continue
            end
            onlyReplayed = setdiff(given, recorded);
            onlyRecorded = setdiff(recorded, given);
            if isempty(onlyReplayed) && isempty(onlyRecorded)
                what = "the same rows in another order";
            else
                what = sprintf('calibration row(s) %s only in the splits study.m makes, %s only in the record', ...
                    listText(onlyReplayed), listText(onlyRecorded));
            end
            error('patworks:app:StudySplits', ['Fold %d, %s rows: %s (Splits.Folds in manifest.json). The ' ...
                'split record and the script disagree, so one of them was edited after export. %s'], ...
                k, sets(s, 3), what, bundleRecovery());
        end
    end
end

function comparePredictions(got, reference, tolerance, source, manifest)
    rows = double(reference.Rows(:));
    expected = reference.Predictions;
    if isnumeric(expected) || islogical(expected)
        expected = double(expected(:));
        same = (isnumeric(got) || islogical(got)) && numel(got) == numel(expected);
        if same
            same = all(withinTolerance(double(got(:)), expected, tolerance));
        end
    else
        expected = reshape(string(expected), [], 1);
        same = numel(got) == numel(expected) && all(reshape(string(got), [], 1) == expected);
    end
    if ~same
        error('patworks:app:StudyPrediction', ['The predictions of %s for the reference calibration rows %s ' ...
            'differ from those the study recorded (Reference in manifest.json, relative tolerance %g). ' ...
            'The data and splits agree, so the model differs: check the PATworks version (%s now, %s at ' ...
            'export), or export the workflow again.'], source, listText(rows), tolerance, ...
            patworks.version, string(manifest.PATworks));
    end
end

function tf = withinTolerance(got, expected, tolerance)
    tf = abs(got - expected) <= tolerance .* max(1, abs(expected)) | (isnan(got) & isnan(expected));
end

function value = numberOrNaN(value)
    % A number of the manifest (null is read as []).
    if isempty(value)
        value = NaN;
    end
    value = double(value);
end

function value = rowColumn(rows)
    if islogical(rows)
        rows = find(rows);
    end
    value = reshape(double(rows), [], 1);
end

function text = listText(values)
    if isempty(values)
        text = "none";
        return
    end
    values = reshape(values, 1, []);
    shown = values(1:min(8, numel(values)));
    text = strjoin(compose("%d", shown), ", ");
    if numel(values) > numel(shown)
        text = text + ", ...";
    end
end

function entry = fileEntry(manifest, path)
    entry = [];
    listed = entries(manifest.Files);
    for k = 1:numel(listed)
        if string(listed{k}.Path) == path
            entry = listed{k};
            return
        end
    end
end

function items = entries(value)
    % A JSON array of objects as a cell of structs (one object, an array of
    % alike objects and an array of different objects all decode
    % differently; null and [] are no entries).
    if isempty(value)
        items = {};
    elseif isstruct(value)
        items = num2cell(reshape(value, [], 1));
    elseif iscell(value)
        items = reshape(value, [], 1);
    else
        items = {};
    end
end

function checks = addCheck(checks, check, status, detail)
    checks.Check(end+1, 1) = string(check);
    checks.Status(end+1, 1) = string(status);
    checks.Detail(end+1, 1) = string(detail);
end

function text = dataMessage(detail)
    text = sprintf(['%s Replay with the data the study was exported from (manifest.json, Data); if ' ...
        'the data was meant to change, open the workflow on it and export a new study. The study ' ...
        'folder is unchanged.'], detail);
end

function changed(detail)
    error('patworks:app:StudyFileChanged', '%s %s', detail, bundleRecovery());
end

function text = bundleRecovery()
    text = ['Restore the study folder from its original copy, or export the workflow again. ' ...
        'The study folder is unchanged.'];
end

function vars__ = runStudyScript(code__, name__, data__) %#ok<INUSD> data__ is read by eval
    % Run the study script with the data in the variable NAME__ and return
    % the variables generateCode assigns ([] when it does not make one).
    [curated, cal, y, splits, recipe, selector, model, fitted, cv, pca, pcaFitted, t2, q, ...
        exploreSamples] = deal([]);
    eval(char(name__ + " = data__;"));
    eval(char(code__));
    vars__ = struct();
    vars__.curated = curated;
    vars__.cal = cal;
    vars__.y = y;
    vars__.splits = splits;
    vars__.recipe = recipe;
    vars__.selector = selector;
    vars__.model = model;
    vars__.fitted = fitted;
    vars__.cv = cv;
    vars__.pca = pca;
    vars__.pcaFitted = pcaFitted;
    vars__.t2 = t2;
    vars__.q = q;
    vars__.exploreSamples = exploreSamples;
end
