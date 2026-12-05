function report = benchmarkPort(label, options)
    %benchmarkPort - Measure calibration and prediction preprocessing speed
    %   REPORT = benchmarkPort(LABEL) runs paired cases at four matrix sizes
    %   and writes artifacts/benchmark_matlab_LABEL.json. LABEL identifies a
    %   measurement such as "baseline" or "optimized". Run Python timings
    %   separately so the processes do not compete for compute resources.
    %
    %   REPORT = benchmarkPort(...,Profile=true) also profiles Whittaker and
    %   the AirPls, MSC, and centering pipeline after timing has completed.
    %   The profile is saved as artifacts/profile_LABEL.mat.
    %
    %   See also timeit, profile, patworks.Pipeline

    arguments
        label {mustBeTextScalar} = "baseline"
        options.Profile (1,1) {mustBeA(options.Profile, 'logical')} = false
    end
    label = string(label);
    if isempty(regexp(label, '^[A-Za-z0-9_-]+$', 'once'))
        error('patworks:InvalidBenchmarkLabel', ...
            'Label must contain letters, numbers, underscores, or dashes.');
    end
    repositoryRoot = fileparts(fileparts(mfilename('fullpath')));
    addpath(repositoryRoot);
    outputDirectory = fullfile(repositoryRoot, 'artifacts');
    if ~isfolder(outputDirectory)
        mkdir(outputDirectory);
    end
    report.schemaVersion = 1;
    report.metadata = struct( ...
        'implementation', "MATLAB", ...
        'label', label, ...
        'sourceCommit', upstreamCommit(repositoryRoot), ...
        'matlabVersion', string(version), ...
        'matlabRelease', string(version('-release')), ...
        'platform', string(computer), ...
        'blasVersion', string(version('-blas')), ...
        'maxComputationalThreads', maxNumCompThreads, ...
        'threadEnvironment', struct( ...
            'OMP_NUM_THREADS', string(getenv('OMP_NUM_THREADS')), ...
            'MKL_NUM_THREADS', string(getenv('MKL_NUM_THREADS')), ...
            'OPENBLAS_NUM_THREADS', string(getenv('OPENBLAS_NUM_THREADS'))), ...
        'timingMethod', "Warmed timeit; two outputs for fitTransform, one for transform", ...
        'inputFormulaVersion', 1, ...
        'trainSampleOffset', 0, ...
        'predictionSampleOffset', 32, ...
        'notes', "Timing excludes startup, input construction, and I/O. Numeric summaries are diagnostics, not a replacement for fixtures.");
    names = ["snv", "msc", "emsc", "sg_derivative", ...
        "whittaker", "airpls", "pipeline"];
    sizes = [20 256; 128 2048; 1000 3000; 1 2048];
    records = cell(size(sizes, 1)*numel(names), 1);
    nextRecord = 1;
    for sizeIndex = 1:size(sizes, 1)
        nPrediction = sizes(sizeIndex, 1);
        nFeatures = sizes(sizeIndex, 2);
        nTrain = min(32, nPrediction);
        if nPrediction == 1
            nTrain = 32;
        end
        Xtrain = spectra(nTrain, nFeatures, 0);
        Xtest = spectra(nPrediction, nFeatures, 32);
        inputTrainSummary = numericSummary(Xtrain);
        inputTestSummary = numericSummary(Xtest);
        for nameIndex = 1:numel(names)
            name = names(nameIndex);
            if nPrediction >= 1000 && any(name == ["airpls", "pipeline"])
                continue
            end
            template = makeTransformer(name);
            [trainResult, fitted] = fitTransform(template, Xtrain);
            predictionResult = transform(fitted, Xtest);
            % Explicitly warm both operations before the timeit sampling.
            [~, ~] = fitTransform(template, Xtrain);
            transform(fitted, Xtest);
            fitSeconds = timeit(@() fitTransform(template, Xtrain), 2);
            transformSeconds = timeit(@() transform(fitted, Xtest), 1);
            records{nextRecord} = struct( ...
                'name', name, 'nTrain', nTrain, ...
                'nPrediction', nPrediction, 'nFeatures', nFeatures, ...
                'fitTransformSeconds', fitSeconds, ...
                'transformSeconds', transformSeconds, ...
                'inputTrainSummary', inputTrainSummary, ...
                'inputTestSummary', inputTestSummary, ...
                'trainSummary', numericSummary(trainResult), ...
                'predictionSummary', numericSummary(predictionResult));
            nextRecord = nextRecord + 1;
            fprintf(['%-14s train=%dx%d, prediction=%dx%d: ' ...
                'fitTransform=%.6gs, transform=%.6gs\n'], ...
                name, nTrain, nFeatures, nPrediction, nFeatures, ...
                fitSeconds, transformSeconds);
        end
    end
    report.cases = vertcat(records{1:nextRecord-1});
    if options.Profile
        profile clear
        profile on
        stopProfile = onCleanup(@() profile('off'));
        Xtrain = spectra(32, 2048, 0);
        Xtest = spectra(128, 2048, 32);
        for name = ["whittaker", "pipeline"]
            [~, fitted] = fitTransform(makeTransformer(name), Xtrain);
            transform(fitted, Xtest);
        end
        profile off
        clear stopProfile
        profileInfo = profile('info');
        profilePath = fullfile(outputDirectory, "profile_" + label + ".mat");
        save(profilePath, 'profileInfo');
        report.metadata.profilePath = profilePath;
    end
    destination = fullfile(outputDirectory, ...
        "benchmark_matlab_" + label + ".json");
    encoded = jsonencode(report, PrettyPrint=true);
    fileId = fopen(destination, 'w', 'n', 'UTF-8');
    if fileId < 0
        error('patworks:BenchmarkWriteFailed', ...
            'Cannot open the benchmark output file for writing.');
    end
    closeFile = onCleanup(@() fclose(fileId));
    fprintf(fileId, '%s\n', encoded);
    clear closeFile
    fprintf('Wrote %s\n', destination);
end

function transformer = makeTransformer(name)
    %makeTransformer - Construct a benchmark case with paired Python defaults
    switch name
        case "snv"
            transformer = patworks.preprocessing.SNV();
        case "msc"
            transformer = patworks.preprocessing.MSC();
        case "emsc"
            transformer = patworks.preprocessing.EMSC();
        case "sg_derivative"
            transformer = patworks.preprocessing.SavGol( ...
                Window=11, PolyOrder=2, Derivative=1);
        case "whittaker"
            transformer = patworks.preprocessing.WhittakerFilter();
        case "airpls"
            transformer = patworks.preprocessing.AirPLS();
        case "pipeline"
            transformer = patworks.Pipeline({ ...
                patworks.preprocessing.AirPLS(), ...
                patworks.preprocessing.MSC(), ...
                patworks.preprocessing.StandardScaler(WithStd=false)});
    end
end

function X = spectra(nSamples, nFeatures, sampleOffset)
    %SPECTRA - Match benchmarkPython.py arithmetic and sample indices
    grid = 2*((0:nFeatures-1)/(nFeatures-1)) - 1;
    sample = (0:nSamples-1).' + sampleOffset + 1;
    peakA = exp(-((grid+0.32)/0.18).^2);
    peakB = exp(-((grid-0.37)/0.26).^2);
    peakC = exp(-((grid+0.03)/0.09).^2);
    X = 2 + 0.2*sin(0.11*sample) ...
        + (0.8+0.4*sin(0.17*sample)).*peakA ...
        + (0.9+0.3*cos(0.13*sample)).*peakB ...
        + (0.3+0.05*sin(0.09*sample)).*peakC ...
        + (0.12*cos(0.07*sample)).*grid ...
        + (0.06+0.02*sin(0.05*sample)).*grid.^2 ...
        + (0.015*sin(0.19*sample)).*sin(11*pi*grid) ...
        + (0.008*cos(0.23*sample)).*cos(17*pi*grid);
end

function summary = numericSummary(X)
    %numericSummary - Record output diagnostics without replacing parity tests
    if any(~isfinite(X), 'all')
        error('patworks:NonfiniteBenchmark', ...
            'The benchmark produced nonfinite output.');
    end
    rowWeights = (1:size(X, 1)).';
    featureWeights = 1:size(X, 2);
    summary = struct( ...
        'shape', size(X), ...
        'sum', sum(X, 'all'), ...
        'sumSquares', sum(X.^2, 'all'), ...
        'min', min(X, [], 'all'), ...
        'max', max(X, [], 'all'), ...
        'weightedChecksum', sum(X.*rowWeights.*featureWeights, 'all'), ...
        'first', X(1, 1), ...
        'middle', X(ceil(size(X, 1)/2), ceil(size(X, 2)/2)), ...
        'last', X(end, end));
end

function commit = upstreamCommit(repositoryRoot)
    %upstreamCommit - Read the pinned upstream commit without shell execution
    gitDirectory = fullfile(repositoryRoot, 'upstream', 'patworks', '.git');
    head = strtrim(string(fileread(fullfile(gitDirectory, 'HEAD'))));
    if startsWith(head, "ref: ")
        reference = extractAfter(head, "ref: ");
        referenceFile = fullfile(gitDirectory, strrep(reference, '/', filesep));
        if isfile(referenceFile)
            commit = strtrim(string(fileread(referenceFile)));
        else
            packed = splitlines(string(fileread(fullfile(gitDirectory, 'packed-refs'))));
            entry = packed(endsWith(packed, " " + reference));
            commit = extractBefore(entry(1), " ");
        end
    else
        commit = head;
    end
    if isempty(regexp(commit, '^[a-fA-F0-9]{40}$', 'once'))
        error('patworks:MissingUpstreamCommit', ...
            'The upstream checkout must provide a full Git commit hash.');
    end
end
