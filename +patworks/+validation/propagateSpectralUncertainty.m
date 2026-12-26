function report = propagateSpectralUncertainty(fittedModel, X, options)
    %propagateSpectralUncertainty - Simulate how instrument errors propagate into predictions
    %   R = patworks.validation.propagateSpectralUncertainty(MODEL, X, Name=Value)
    %   adds random instrument perturbations to each spectrum of X (detector
    %   noise, wavelength shift, baseline offset and tilt, multiplicative
    %   gain), predicts every perturbed copy with the fitted MODEL and reports
    %   the spread of the predictions. Use it to see which instrument
    %   imperfection limits a model and how large the resulting prediction
    %   uncertainty is; use patworks.modelSelection.bootstrapPLS for the
    %   uncertainty from the calibration samples.
    %
    %   Inputs:
    %       MODEL - any fitted PATworks model or Pipeline with predict
    %       X     - spectra to perturb (rows = samples)
    %
    %   Options:
    %       NoiseSD           - additive noise SD per variable, scalar or 1-by-p
    %                           (default 0)
    %       ShiftSD           - SD of a horizontal axis shift, in Axis units
    %                           (default 0)
    %       BaselineOffsetSD  - SD of a constant added baseline (default 0)
    %       BaselineSlopeSD   - SD of a random baseline tilt, linear over the axis
    %                           from -1 at the first to +1 at the last variable
    %                           (default 0)
    %       MultiplicativeSD  - relative SD of a multiplicative gain, e.g. path
    %                           length (default 0)
    %       Axis              - axis values, 1-by-p (default Metadata.XAxis or 1:p)
    %       NumSimulations    - perturbed copies per spectrum (default 500, at least 20)
    %       Confidence        - level of the equal-tailed interval (default 0.95)
    %       DecomposeVariance - also simulate each perturbation alone (up to 250
    %                           copies each) for its contribution (default true)
    %       Seed              - seed of the local random streams (default 2300)
    %       Metadata          - metadata passed to predict (default struct())
    %       MaxBatchRows      - largest number of rows per predict call (default 4096)
    %
    %   Result:
    %       NominalPrediction           - prediction of the unperturbed X
    %       MonteCarloMean, TotalAnalyticalSD - mean and SD of the perturbed
    %                                     predictions (n-by-q)
    %       IntervalLower, IntervalUpper - percentile interval at Confidence
    %       PerturbationBias            - MonteCarloMean - NominalPrediction
    %       Components                  - SD from each perturbation alone (NoiseSD,
    %                                     ShiftSD, BaselineSD, MultiplicativeSD)
    %       SummaryTable                - per response: TotalAnalyticalRMSD and the RMS
    %                                     of each component over samples, MeanAbsBias
    %
    %   Notes:
    %       All perturbations default to 0, so set at least one. Shifts are
    %       applied with a second-order Taylor expansion along the axis, which
    %       assumes shifts small relative to band widths. The result describes
    %       instrument effects only, not reference or calibration error.
    %       The tilt is linear in variable number when the axis is evenly
    %       spaced, which is the same thing. On an axis that does not run in
    %       one direction (joined ranges) it is scaled to [-1, 1] between the
    %       smallest and the largest axis value.
    %       If Metadata.XAxis holds missing or infinite values, the tilt is
    %       linear in variable number.
    %       XAxis= is a deprecated alias of Axis= (warns once per session).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration"); test = d.role("test");
    %       model = fit(patworks.regression.PLS(NumComponents=4), cal);
    %       r = patworks.validation.propagateSpectralUncertainty(model, test.X, Axis=cal.Axis, ...
    %           NoiseSD=0.001, ShiftSD=0.5, NumSimulations=100);
    %       disp(r.SummaryTable)
    %
    %   See also assessMethodPerformance, patworks.modelSelection.bootstrapPLS,
    %       patworks.augmentation.AddNoise

    arguments
        fittedModel
        X {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        options.Axis double {mustBeReal,mustBeFinite} = []
        options.XAxis double {mustBeReal,mustBeFinite}   % deprecated alias of Axis
        options.NoiseSD double {mustBeReal,mustBeFinite,mustBeNonnegative} = 0
        options.ShiftSD (1,1) double {mustBeReal,mustBeFinite,mustBeNonnegative} = 0
        options.BaselineOffsetSD (1,1) double {mustBeReal,mustBeFinite,mustBeNonnegative} = 0
        options.BaselineSlopeSD (1,1) double {mustBeReal,mustBeFinite,mustBeNonnegative} = 0
        options.MultiplicativeSD (1,1) double {mustBeReal,mustBeFinite,mustBeNonnegative} = 0
        options.NumSimulations (1,1) double {mustBeInteger,mustBeGreaterThanOrEqual(options.NumSimulations,20)} = 500
        options.Confidence (1,1) double {mustBeGreaterThan(options.Confidence,0),mustBeLessThan(options.Confidence,1)} = 0.95
        options.DecomposeVariance (1,1) logical = true
        options.Metadata (1,1) struct = struct()
        options.MaxBatchRows (1,1) double {mustBeInteger,mustBeGreaterThanOrEqual(options.MaxBatchRows,32)} = 4096
        options.Seed (1,1) double {mustBeInteger,mustBeNonnegative,mustBeLessThanOrEqual(options.Seed,4294967295)} = 2300
    end
    options = patworks.internal.deprecatedOption(options, "XAxis", "Axis", "patworks.validation.propagateSpectralUncertainty", []);

    if ~isobject(fittedModel) || ~isscalar(fittedModel) || ...
            (isprop(fittedModel, 'IsFitted') && ~fittedModel.IsFitted) || ...
            ~ismethod(fittedModel, 'predict')
        error('patworks:validation:UnfittedModel', ...
            'Supply a fitted scalar estimator or Pipeline with a predict method.');
    end

    X = patworks.internal.matrix(X);
    [N, P] = size(X);

    if isempty(options.Axis)
        if isfield(options.Metadata, 'XAxis') && numel(options.Metadata.XAxis) == P
            xAxis = reshape(double(options.Metadata.XAxis), 1, P);
        else
            xAxis = 1:P;
        end
    else
        if numel(options.Axis) ~= P
            error('patworks:validation:AxisMismatch', 'Axis length (%d) must match spectral width (%d).', numel(options.Axis), P);
        end
        xAxis = reshape(double(options.Axis), 1, P);
    end

    noiseSD = double(options.NoiseSD);
    if ~isscalar(noiseSD)
        if numel(noiseSD) ~= P
            error('patworks:validation:NoiseDimension', 'NoiseSD must be scalar or match spectral width (%d).', P);
        end
        noiseSD = reshape(noiseSD, 1, P);
    end

    % Per-row metadata (one entry per spectrum, e.g. a temperature) is
    % tiled with the stacked copies of X, so each perturbed copy is
    % predicted with its own spectrum's values.
    [~, ~, wholeMeta, rowMeta] = patworks.modelSelection.internal.splitRowMetadata( ...
        X, [], options.Metadata);
    evalPredict = @(Xbatch) runModelPredict(fittedModel, Xbatch, wholeMeta, rowMeta, N);

    nominalPred = double(evalPredict(X)); % N x Q
    Q = size(nominalPred, 2);
    B = options.NumSimulations;

    % Precompute spectral derivative dX/dlambda for fast 2nd-order Taylor / exact shift!
    dX = zeros(N, P);
    d2X = zeros(N, P);
    if options.ShiftSD > 0 && P >= 3
        dX = gradientAlongAxis(X, xAxis);
        d2X = gradientAlongAxis(dX, xAxis);
    end
    normGrid = tiltGrid(xAxis);

    specAll = struct('NoiseSD', noiseSD, 'ShiftSD', options.ShiftSD, ...
        'OffsetSD', options.BaselineOffsetSD, 'SlopeSD', options.BaselineSlopeSD, ...
        'MultSD', options.MultiplicativeSD);

    [~, callerCleanup] = patworks.internal.mcStreams(options.Seed, 1, true); %#ok<ASGLU>
    drawsTensor = simulatePerturbedPredictions( ...
        evalPredict, X, dX, d2X, normGrid, B, Q, specAll, options.MaxBatchRows, options.Seed, 1);

    % Summarize drawsTensor: N x Q x B
    mcMean = mean(drawsTensor, 3);
    mcSD = std(drawsTensor, 0, 3);
    pertBias = mcMean - nominalPred;
    loProb = (1 - options.Confidence) / 2;
    hiProb = 1 - loProb;
    sortedDraws = sort(drawsTensor, 3);
    loIdx = max(1, min(B, 1 + (B - 1) * loProb));
    hiIdx = max(1, min(B, 1 + (B - 1) * hiProb));
    loBound = sliceQuantile3D(sortedDraws, loIdx);
    hiBound = sliceQuantile3D(sortedDraws, hiIdx);

    components = struct('NoiseSD', zeros(N, Q), 'ShiftSD', zeros(N, Q), ...
        'BaselineSD', zeros(N, Q), 'MultiplicativeSD', zeros(N, Q));
    if options.DecomposeVariance
        bSub = min(B, 250);
        zeroSpec = struct('NoiseSD', 0, 'ShiftSD', 0, 'OffsetSD', 0, 'SlopeSD', 0, 'MultSD', 0);
        if any(noiseSD > 0)
            sp = zeroSpec; sp.NoiseSD = noiseSD;
            dSub = simulatePerturbedPredictions(evalPredict, X, dX, d2X, normGrid, bSub, Q, sp, options.MaxBatchRows, options.Seed, 10);
            components.NoiseSD = std(dSub, 0, 3);
        end
        if options.ShiftSD > 0
            sp = zeroSpec; sp.ShiftSD = options.ShiftSD;
            dSub = simulatePerturbedPredictions(evalPredict, X, dX, d2X, normGrid, bSub, Q, sp, options.MaxBatchRows, options.Seed, 20);
            components.ShiftSD = std(dSub, 0, 3);
        end
        if options.BaselineOffsetSD > 0 || options.BaselineSlopeSD > 0
            sp = zeroSpec; sp.OffsetSD = options.BaselineOffsetSD; sp.SlopeSD = options.BaselineSlopeSD;
            dSub = simulatePerturbedPredictions(evalPredict, X, dX, d2X, normGrid, bSub, Q, sp, options.MaxBatchRows, options.Seed, 30);
            components.BaselineSD = std(dSub, 0, 3);
        end
        if options.MultiplicativeSD > 0
            sp = zeroSpec; sp.MultSD = options.MultiplicativeSD;
            dSub = simulatePerturbedPredictions(evalPredict, X, dX, d2X, normGrid, bSub, Q, sp, options.MaxBatchRows, options.Seed, 40);
            components.MultiplicativeSD = std(dSub, 0, 3);
        end
    end

    summaryTbl = table( ...
        (1:Q).', ...
        rmsAcrossSamples(mcSD).', ...
        rmsAcrossSamples(components.NoiseSD).', ...
        rmsAcrossSamples(components.ShiftSD).', ...
        rmsAcrossSamples(components.BaselineSD).', ...
        rmsAcrossSamples(components.MultiplicativeSD).', ...
        mean(abs(pertBias), 1).', ...
        'VariableNames', {'Response','TotalAnalyticalRMSD','NoiseRMSD','ShiftRMSD','BaselineRMSD','MultiplicativeRMSD','MeanAbsBias'});

    report = struct( ...
        'NominalPrediction', nominalPred, ...
        'MonteCarloMean', mcMean, ...
        'TotalAnalyticalSD', mcSD, ...
        'PerturbationBias', pertBias, ...
        'IntervalLower', loBound, ...
        'IntervalUpper', hiBound, ...
        'Confidence', options.Confidence, ...
        'Components', components, ...
        'SummaryTable', summaryTbl, ...
        'NumSimulations', B, ...
        'Seed', options.Seed);
end

function normGrid = tiltGrid(xAxis)
    % Unit tilt: linear over the axis, -1 at the first and +1 at the last
    % variable. Evenly spaced axes, ascending or descending, use linspace.
    % An axis with missing values (from Metadata.XAxis) has no positions to
    % follow and also falls back to the variable number.
    P = numel(xAxis);
    normGrid = linspace(-1, 1, P);
    if P < 3 || ~all(isfinite(xAxis))
        return
    end
    steps = diff(xAxis);
    meanStep = mean(steps);
    if all(abs(steps - meanStep) <= 1e-9 * abs(meanStep))
        return
    end
    low = min(xAxis);
    high = max(xAxis);
    if xAxis(P) < xAxis(1)
        normGrid = 2 * (high - xAxis) / (high - low) - 1;
    else
        normGrid = 2 * (xAxis - low) / (high - low) - 1;
    end
end

function out = runModelPredict(model, Xbatch, wholeMeta, rowMeta, N)
    meta = wholeMeta;
    rowNames = fieldnames(rowMeta);
    if ~isempty(rowNames)
        copies = size(Xbatch, 1) / N;
        meta = patworks.modelSelection.internal.sliceMetadata( ...
            wholeMeta, rowMeta, repmat((1:N).', copies, 1), rowNames);
    end
    if isempty(fieldnames(meta))
        out = model.predict(Xbatch);
        return
    end
    try
        out = model.predict(Xbatch, Metadata=meta);
    catch problem
        % Only a model whose predict takes no Metadata option is retried
        % without it; any other error is the caller's to see.
        if ~rejectsOptions(problem)
            rethrow(problem);
        end
        out = model.predict(Xbatch);
    end
end

function tf = rejectsOptions(problem)
    % As Pipeline: predict does not accept the Metadata name-value option.
    identifier = string(problem.identifier);
    tf = any(identifier == ["MATLAB:TooManyInputs", "MATLAB:maxrhs"]) || ...
        contains(identifier, ["NameValue", "nameValue", "UnrecognizedParameter", ...
        "InvalidParameter"]);
end

function draws = simulatePerturbedPredictions(evalPredict, X, dX, d2X, normGrid, B, Q, spec, maxBatchRows, seed, streamOffset)
    [N, P] = size(X);
    draws = zeros(N, Q, B);
    simsPerChunk = max(1, floor(maxBatchRows / N));
    chunkIdx = 0;
    for bStart = 1:simsPerChunk:B
        bEnd = min(B, bStart + simsPerChunk - 1);
        m = bEnd - bStart + 1;
        chunkIdx = chunkIdx + 1;
        st = patworks.internal.mcStreams(seed, streamOffset * 1000 + chunkIdx);

        % Stack m copies of X: rows ordered [sample 1..N for sim 1; sample 1..N for sim 2; ...]
        Xstack = repmat(X, m, 1);
        nRows = N * m;

        if spec.ShiftSD > 0
            delta = spec.ShiftSD * randn(st, nRows, 1);
            dXstack = repmat(dX, m, 1);
            d2Xstack = repmat(d2X, m, 1);
            Xstack = Xstack + delta .* dXstack + (0.5 * delta.^2) .* d2Xstack;
        end
        if spec.MultSD > 0
            gain = 1 + spec.MultSD * randn(st, nRows, 1);
            Xstack = Xstack .* gain;
        end
        if spec.OffsetSD > 0
            Xstack = Xstack + spec.OffsetSD * randn(st, nRows, 1);
        end
        if spec.SlopeSD > 0
            slopes = spec.SlopeSD * randn(st, nRows, 1);
            Xstack = Xstack + slopes * normGrid;
        end
        if any(spec.NoiseSD > 0)
            Xstack = Xstack + randn(st, nRows, P) .* spec.NoiseSD;
        end

        predChunk = double(evalPredict(Xstack)); % (N*m) x Q
        draws(:, :, bStart:bEnd) = permute(reshape(predChunk, N, m, Q), [1 3 2]);
    end
end

function G = gradientAlongAxis(Y, xAxis)
    [~, P] = size(Y);
    G = zeros(size(Y));
    dxMid = xAxis(3:P) - xAxis(1:P-2);
    G(:, 2:P-1) = (Y(:, 3:P) - Y(:, 1:P-2)) ./ dxMid;
    G(:, 1) = (Y(:, 2) - Y(:, 1)) / (xAxis(2) - xAxis(1));
    G(:, P) = (Y(:, P) - Y(:, P-1)) / (xAxis(P) - xAxis(P-1));
end

function qMat = sliceQuantile3D(sorted3D, h)
    lo = floor(h);
    hi = ceil(h);
    frac = h - lo;
    qMat = sorted3D(:, :, lo) + frac * (sorted3D(:, :, hi) - sorted3D(:, :, lo));
end

function v = rmsAcrossSamples(M)
    v = sqrt(mean(M.^2, 1));
end
