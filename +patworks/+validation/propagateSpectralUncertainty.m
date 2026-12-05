function report = propagateSpectralUncertainty(fittedModel, X, options)
    %propagateSpectralUncertainty - Monte Carlo instrument-perturbation propagation
    %   R = patworks.validation.propagateSpectralUncertainty(MODEL, X)
    %   propagates realistic spectrometer perturbations (detector noise,
    %   wavelength registration jitter, additive baseline offset/tilt, and
    %   multiplicative pathlength gain) through any fitted PATworks model or
    %   Pipeline using batched BLAS prediction evaluations.
    %
    %   Options:
    %       XAxis             - Physical spectral coordinate vector (1-by-P; defaults to 1:P)
    %       NoiseSD           - Additive channel noise SD (scalar or 1-by-P; default 0)
    %       ShiftSD           - Horizontal axis shift SD in XAxis units (default 0)
    %       BaselineOffsetSD  - Additive constant baseline offset SD (default 0)
    %       BaselineSlopeSD   - Additive linear baseline tilt SD across [-1,1] (default 0)
    %       MultiplicativeSD  - Multiplicative gain/pathlength relative SD (default 0)
    %       NumSimulations    - Monte Carlo draws per query spectrum (default 500)
    %       Confidence        - Equal-tailed prediction interval level (default 0.95)
    %       DecomposeVariance - Estimate individual perturbation SD contributions (default true)
    %       Metadata          - Static pipeline metadata struct (default struct())
    %       MaxBatchRows      - Maximum stacked rows per predict() call (default 4096)
    %       Seed              - Deterministic mrg32k3a seed (default 2300)
    %
    %   See also patworks.validation.assessMethodPerformance, patworks.Pipeline

    arguments
        fittedModel
        X {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        options.XAxis double {mustBeReal,mustBeFinite} = []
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

    if ~isobject(fittedModel) || ~isscalar(fittedModel) || ...
            (isprop(fittedModel, 'IsFitted') && ~fittedModel.IsFitted) || ...
            ~ismethod(fittedModel, 'predict')
        error('patworks:validation:UnfittedModel', ...
            'Supply a fitted scalar estimator or Pipeline with a predict method.');
    end

    X = patworks.internal.matrix(X);
    [N, P] = size(X);

    if isempty(options.XAxis)
        if isfield(options.Metadata, 'XAxis') && numel(options.Metadata.XAxis) == P
            xAxis = reshape(double(options.Metadata.XAxis), 1, P);
        else
            xAxis = 1:P;
        end
    else
        if numel(options.XAxis) ~= P
            error('patworks:validation:AxisMismatch', 'XAxis length (%d) must match spectral width (%d).', numel(options.XAxis), P);
        end
        xAxis = reshape(double(options.XAxis), 1, P);
    end

    noiseSD = double(options.NoiseSD);
    if ~isscalar(noiseSD)
        if numel(noiseSD) ~= P
            error('patworks:validation:NoiseDimension', 'NoiseSD must be scalar or match spectral width (%d).', P);
        end
        noiseSD = reshape(noiseSD, 1, P);
    end

    meta = options.Metadata;
    evalPredict = @(Xbatch) runModelPredict(fittedModel, Xbatch, meta);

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
    normGrid = linspace(-1, 1, P);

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

function out = runModelPredict(model, Xbatch, meta)
    if ~isempty(fieldnames(meta))
        try
            out = model.predict(Xbatch, Metadata=meta);
            return
        catch
        end
    end
    out = model.predict(Xbatch);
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
