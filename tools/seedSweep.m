function report = seedSweep(options)
    %seedSweep - Rerun the Stochastic tests with shifted data seeds
    %   REPORT = seedSweep() runs every test tagged 'Stochastic' under tests/
    %   once per seed offset 0..19. Each run sets the environment variable
    %   PATWORKS_TEST_SEED_OFFSET, which testSupport.seed adds to the seeds of
    %   the tagged tests' data streams, so every run draws new data. A test
    %   that passes at offset 0 (the CI numbers) but fails at another offset
    %   holds only for a lucky draw: its tolerance or assumption needs work.
    %
    %   REPORT = seedSweep(Offsets=O,Tag=T,FailOnFlaky=F) chooses the
    %   offsets (default 0:19), the tag (default "Stochastic") and whether to
    %   raise patworks:ci:SeedSweepFailed when a test fails for any offset
    %   (default true). REPORT has fields Offsets, Tests (one row per test:
    %   Name, FailedOffsets, IncompleteOffsets, Failures) and Flaky (names
    %   that failed for some offset). Failures has one element per failed
    %   offset: Offset, Event (such as "VerificationFailed") and Report, the
    %   diagnostic of the first failing check (at most 60 lines), which names
    %   the assertion, its values and its line in the test. A summary with
    %   these diagnostics is printed and written to
    %   artifacts/seed-sweep/summary.json. The environment variable, path,
    %   figure visibility and global random state are restored on exit.
    %
    %   REPORT = seedSweep(...,Folder=D,OutputFolder=P) sweeps the tests under
    %   the folder D (default tests/) and writes the summary to P.
    %
    %   Example:
    %       addpath('tools'); report = seedSweep(Offsets=0:4);
    %
    %   See also ciValidate, testSupport.seed
    arguments
        options.Offsets (1,:) double {mustBeInteger, mustBeNonnegative} = 0:19
        options.Tag (1,1) string = "Stochastic"
        options.FailOnFlaky (1,1) logical = true
        options.Folder (1,1) string = ""
        options.OutputFolder (1,1) string = ""
    end
    root = fileparts(fileparts(mfilename('fullpath')));
    originalOffset = getenv('PATWORKS_TEST_SEED_OFFSET');
    originalPath = path;
    originalVisibility = get(groot, 'DefaultFigureVisible');
    originalState = rng;
    cleanup = onCleanup(@() restore(originalOffset, originalPath, originalVisibility, originalState)); %#ok<NASGU>
    addpath(root, fullfile(root, 'tests'));
    set(groot, 'DefaultFigureVisible', 'off');

    folder = options.Folder;
    if folder == "", folder = string(fullfile(root, 'tests')); end
    listing = dir(fullfile(folder, '**', '*Test.m'));
    files = sort(string(fullfile({listing.folder}, {listing.name})));
    selector = matlab.unittest.selectors.HasTag(options.Tag);
    pieces = cell(1, numel(files));
    for index = 1:numel(files)
        pieces{index} = matlab.unittest.TestSuite.fromFile(files(index), selector);
    end
    suite = [pieces{:}];
    if isempty(suite)
        error('patworks:ci:NoStochasticTests', 'No tests are tagged %s.', options.Tag);
    end
    names = string({suite.Name}).';
    failed = false(numel(names), numel(options.Offsets));
    incomplete = false(numel(names), numel(options.Offsets));
    failures = repmat({struct('Offset', {}, 'Event', {}, 'Report', {})}, numel(names), 1);
    runner = matlab.unittest.TestRunner.withNoPlugins();
    runner.addPlugin(matlab.unittest.plugins.DiagnosticsRecordingPlugin);
    figuresBefore = findall(groot, 'Type', 'figure');
    for k = 1:numel(options.Offsets)
        offset = options.Offsets(k);
        setenv('PATWORKS_TEST_SEED_OFFSET', sprintf('%d', offset));
        results = runner.run(suite);
        [~, position] = ismember(string({results.Name}), names);
        failed(position, k) = [results.Failed];
        incomplete(position, k) = [results.Incomplete] & ~[results.Failed];
        for index = find([results.Failed])
            failures{position(index)}(end + 1) = firstFailure(results(index), offset);
        end
        figures = findall(groot, 'Type', 'figure');
        delete(figures(~ismember(figures, figuresBefore)));
        fprintf('Offset %2d: %d of %d tagged tests failed.\n', offset, nnz(failed(:, k)), numel(names));
    end

    tests = struct('Name', cellstr(names), 'FailedOffsets', [], 'IncompleteOffsets', [], ...
        'Failures', failures);
    for index = 1:numel(names)
        tests(index).FailedOffsets = options.Offsets(failed(index, :));
        tests(index).IncompleteOffsets = options.Offsets(incomplete(index, :));
    end
    flaky = names(any(failed, 2));
    report = struct('Tag', options.Tag, 'Offsets', options.Offsets, 'NumTests', numel(names), ...
        'Tests', tests, 'Flaky', flaky);

    fprintf('\nSeed sweep over offsets %s: %d tagged tests, %d fail for some offset.\n', ...
        mat2str(options.Offsets), numel(names), numel(flaky));
    for index = find(any(failed, 2)).'
        fprintf('  %s fails at offsets %s\n', names(index), mat2str(options.Offsets(failed(index, :))));
        for failure = tests(index).Failures
            fprintf('    Offset %d, %s:\n', failure.Offset, failure.Event);
            fprintf('      %s\n', splitlines(failure.Report));
        end
    end
    destination = options.OutputFolder;
    if destination == "", destination = string(fullfile(root, 'artifacts', 'seed-sweep')); end
    if ~isfolder(destination), mkdir(destination); end
    id = fopen(fullfile(destination, 'summary.json'), 'w', 'n', 'UTF-8');
    if id >= 0
        fprintf(id, '%s', jsonencode(report, PrettyPrint=true));
        fclose(id);
    end
    if options.FailOnFlaky && ~isempty(flaky)
        error('patworks:ci:SeedSweepFailed', ...
            '%d Stochastic tests fail for some seed offset: %s', numel(flaky), strjoin(flaky, ', '));
    end
end

function failure = firstFailure(result, offset)
    % The first record of a failing check or an error in RESULT; logged
    % diagnostics and unmet assumptions are not failures.
    failure = struct('Offset', offset, 'Event', "unknown", 'Report', "no diagnostic recorded");
    if ~isfield(result.Details, 'DiagnosticRecord')
        return
    end
    for record = result.Details.DiagnosticRecord(:).'
        event = string(record.Event);
        if ~ismember(event, ["DiagnosticLogged" "AssumptionFailed"])
            lines = splitlines(strtrim(string(record.Report)));
            lines = lines(1:min(60, numel(lines)));
            failure.Event = event;
            failure.Report = strjoin(lines, newline);
            return
        end
    end
end

function restore(offset, oldPath, visibility, state)
    setenv('PATWORKS_TEST_SEED_OFFSET', offset);
    path(oldPath);
    set(groot, 'DefaultFigureVisible', visibility);
    rng(state);
end
