function [Z, info] = removeCosmicRays(X, groups, options)
    %removeCosmicRays - Repair cosmic-ray spikes by comparing repeat acquisitions
    %   [Z, INFO] = patworks.preprocessing.removeCosmicRays(X, GROUPS) compares
    %   repeat acquisitions of the same stable material channel by channel and
    %   replaces positive, narrow excursions (cosmic rays) of one acquisition
    %   by the value of an unaffected acquisition of the same group. X is an
    %   n-by-p matrix of dark-corrected counts (acquisitions in rows) or a
    %   SpectralData; GROUPS gives one acquisition-group ID per row (numbers,
    %   text or categorical; for a SpectralData also the name of a Samples
    %   column). Rows are only ever compared within their group. Z is X with
    %   the repaired values (a SpectralData for a SpectralData input); X itself
    %   is kept in INFO.Original.
    %
    %   This is a function, not a preprocessing step: every decision needs the
    %   other acquisitions of the same group, so it cannot be fitted once and
    %   applied to a new spectrum on its own. Run it before modelling. For a
    %   single acquisition use HampelFilter, which works along the axis.
    %
    %   Methods (Method=...):
    %       "auto"       - "pair" for groups of two, "replicates" for three or more
    %       "pair"       - robust gain and offset between the two rows, a noise
    %                      model with the noise of both rows, and a global
    %                      compatibility check; replaces narrow positive
    %                      excursions from the other row; a broad excursion
    %                      (a band in one row only) or a flagged donor is kept
    %                      and reported for review
    %       "replicates" - each row against the median of the other rows of its
    %                      group; repaired from the clean peers; each row is
    %                      corrected separately
    %       "ubs"        - the owner's upper-bound-spectrum rule (historical
    %                      reference): c in [0, 1] minimising the legacy
    %                      objective (found exactly, without simulannealbnd),
    %                      then A > cB + 3.5*sqrt(Gain*min(A, cB) + SigNu) is
    %                      replaced by cB; a clean gain change between the two
    %                      rows flags every channel of the brighter one.
    %                      Threshold, Width and MaxEventWidth do not apply;
    %                      a flagged run whose donor channel is saturated
    %                      (SaturationLevel) goes to review, not replaced
    %   A group of one row is kept unchanged (disposition "incomplete").
    %
    %   Options:
    %       Method          - "auto", "pair", "replicates" or "ubs" (default "auto")
    %       Threshold       - limit of the standardized excess z (default 5);
    %                         an event is a run of z > Threshold/2 that contains
    %                         a channel with z > Threshold
    %       Gain            - detector gain in counts per photoelectron
    %                         (default 1): shot-noise variance is Gain*counts;
    %                         used by every method
    %       ReadVariance    - signal-independent variance in counts^2: read
    %                         noise plus dark-current shot noise (default 0);
    %                         used by every method
    %       ReadNoise       - the same term as an SD in counts,
    %                         ReadVariance = ReadNoise^2 (default 0)
    %       SigNu           - the same term under its name in the UBS rule:
    %                         the read-noise variance in counts^2 (default 0;
    %                         25 for a 5-count read noise). Give at most one of
    %                         ReadVariance, ReadNoise and SigNu
    %       NoiseModel      - a struct from estimateDetectorNoise; sets Gain
    %                         (unless NaN) and ReadVariance (default none).
    %                         Giving an option it sets as well is an error
    %       Width           - channels added on each side of an event before it
    %                         is replaced (default 1)
    %       MaxEventWidth   - widest event, in channels, that is replaced
    %                         (default 5); wider ones go to review
    %       MaxNoiseRatio   - largest robust SD of z before a pair or row is a
    %                         global mismatch and nothing is replaced (default 3)
    %       MaxFlagFraction - largest fraction of channels with |z| > Threshold
    %                         before a global mismatch (default 0.05)
    %       Offset          - fit an intensity offset as well as a gain
    %                         (default true)
    %       SaturationLevel - counts at or above which a channel is saturated
    %                         (default Inf); saturated channels are left out of
    %                         the scale fit and never serve as donors
    %       DetectOnly      - report flags and replacement values but change
    %                         nothing (default false)
    %       ScanIDs         - one unique ID per row (default the row numbers);
    %                         orders the rows within a group: default IDs by
    %                         row, numeric IDs by value, text or categorical
    %                         IDs as text ("10" before "9"); the first row of
    %                         a pair is A
    %       XAxis           - axis of the p channels (default the SpectralData
    %                         axis, else 1:p); a SpectralData axis must match
    %
    %   Result INFO:
    %       Original, Corrected - n-by-p input and output
    %       Flagged         - channels judged cosmic rays (repair regions)
    %       Replaced        - channels changed (none with DetectOnly=true)
    %       Review          - channels of events kept for review
    %       ReplacementValue, Donor, DonorCount - the donor value, the first
    %                         donor row and the number of donor rows of each
    %                         flagged channel (NaN or 0 elsewhere)
    %       Limit, Score    - per channel: the intensity above which it is an
    %                         excursion, and its standardized excess z
    %       Scale, Offset   - n-by-1 gain and offset of each row's comparison
    %       Scans           - table, one row per spectrum (group, method,
    %                         noise ratio, counts, disposition, reason)
    %       Events          - table, one row per event (channels, width, peak,
    %                         action "replaced", "flagged" or "review", reason
    %                         BroadEvent, DonorFlagged, DonorSaturated,
    %                         NoCleanDonor or GlobalMismatch, donor rows)
    %       Changes         - table, one row per flagged channel (original and
    %                         replacement value, donor, replaced)
    %       Thresholds      - the options that set the limits, with the
    %                         resolved Gain, ReadVariance (also as ReadNoise
    %                         and SigNu) and NoiseSource ("options" or
    %                         "NoiseModel (<method>)")
    %       Aggregate       - per-group median of the original rows (reported
    %                         only; it never replaces a row), AggregateGroups
    %       XAxis, Method
    %
    %   Notes:
    %       Noise model: an acquisition at level L counts has variance
    %       max(Gain*max(L,0) + ReadVariance, Gain^2); estimate Gain and
    %       ReadVariance with estimateDetectorNoise. The pair score is
    %       z = (A - cB - o) / sqrt(var(L) + c^2*var((L-o)/c)) at the lower
    %       level L = min(A, cB + o), so a spike does not inflate its own noise.
    %       For data that are not counts, set Gain and ReadVariance so that
    %       INFO.Scans.NoiseRatio is near 1.
    %       A hit present in both acquisitions of a pair at the same channel
    %       cannot be told from a band and is not detected. Replacing values
    %       from another acquisition makes the rows dependent; compare raw and
    %       corrected results in repeatability studies.
    %       Design: docs/design/COSMIC_RAY_REMOVAL.md.
    %
    %   Example:
    %       x = 1:300;
    %       band = 1000 + 3000 ./ (1 + ((x - 150) / 4).^2);
    %       X = round([band; 0.98 * band]);      % two acquisitions
    %       X(1, 90) = X(1, 90) + 5000;          % a cosmic ray in the first
    %       [Z, info] = patworks.preprocessing.removeCosmicRays(X, [1 1]);
    %       disp(info.Events(:, ["OriginalRow" "FirstChannel" "Action"]))
    %
    %   References:
    %       Zhang D, Jallad KN, Ben-Amotz D (2001). Stripping of cosmic spike
    %         spectral artifacts using a new upper-bound spectrum algorithm.
    %         Appl. Spectrosc. 55(11):1523. doi:10.1366/0003702011953757
    %       The pair and replicate methods, the noise model and the exact
    %       UBS search are PATworks designs, not part of that paper.
    %
    %   See also estimateDetectorNoise, HampelFilter, MedianFilter,
    %   patworks.SpectralData
    arguments
        X
        groups
        options.Method (1,1) string {mustBeMember(options.Method, ["auto", "pair", "replicates", "ubs"])} = "auto"
        options.Threshold (1,1) double {mustBeReal, mustBeFinite, mustBePositive} = 5
        options.Gain (1,1) double {mustBeReal, mustBeFinite, mustBePositive}
        options.ReadVariance (1,1) double {mustBeReal, mustBeFinite, mustBeNonnegative}
        options.ReadNoise (1,1) double {mustBeReal, mustBeFinite, mustBeNonnegative}
        options.SigNu (1,1) double {mustBeReal, mustBeFinite, mustBeNonnegative}
        options.NoiseModel (1,1) struct
        options.Width (1,1) double {mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative} = 1
        options.MaxEventWidth (1,1) double {mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 5
        options.MaxNoiseRatio (1,1) double {mustBeReal, mustBeFinite, mustBePositive} = 3
        options.MaxFlagFraction (1,1) double {mustBeReal, mustBeFinite, mustBePositive, mustBeLessThanOrEqual(options.MaxFlagFraction, 1)} = 0.05
        options.Offset (1,1) logical = true
        options.SaturationLevel (1,1) double {mustBeReal} = Inf
        options.DetectOnly (1,1) logical = false
        options.ScanIDs = []
        options.XAxis = []
    end

    if isnan(options.SaturationLevel)
        error('patworks:preprocessing:CosmicRayInput', ...
            'SaturationLevel must be a number (Inf: no saturation).');
    end
    options = resolveNoise(options);
    [X, source, axis, groups] = unwrapInput(X, groups);
    [n, p] = size(X);
    axis = resolveAxis(options.XAxis, axis, p);
    [labels, groupOf] = groupIndex(groups, n);
    [ids, orderKey] = scanIds(options.ScanIDs, n);
    saturated = X >= options.SaturationLevel;

    flagged = false(n, p);
    review = false(n, p);
    donor = zeros(n, p);
    donorCount = zeros(n, p);
    replacement = NaN(n, p);
    limit = NaN(n, p);
    score = NaN(n, p);
    scale = NaN(n, 1);
    offset = NaN(n, 1);
    noiseRatio = NaN(n, 1);
    mismatch = false(n, 1);
    rowMethod = strings(n, 1);
    groupReason = strings(n, 1);
    events = emptyEvents();
    aggregate = zeros(numel(labels), p);

    for g = 1:numel(labels)
        rows = find(groupOf == g);
        [~, order] = sort(orderKey(rows));
        rows = rows(order);
        aggregate(g, :) = median(X(rows, :), 1);
        method = resolveMethod(options.Method, numel(rows), labels(g));
        rowMethod(rows) = method;
        switch method
            case "none"
                continue
            case "ubs"
                part = ubsGroup(X, saturated, rows, options);
            case "pair"
                part = pairGroup(X, saturated, rows, options);
            otherwise
                part = replicateGroup(X, saturated, rows, options);
        end
        flagged(rows, :) = part.Flag;
        review(rows, :) = part.Review;
        donor(rows, :) = part.Donor;
        donorCount(rows, :) = part.DonorCount;
        replacement(rows, :) = part.Replacement;
        limit(rows, :) = part.Limit;
        score(rows, :) = part.Score;
        scale(rows) = part.Scale;
        offset(rows) = part.Offset;
        noiseRatio(rows) = part.NoiseRatio;
        mismatch(rows) = part.Mismatch;
        groupReason(rows) = part.GroupReason;
        events = [events, part.Events]; %#ok<AGROW>
    end

    replaced = flagged & ~options.DetectOnly;
    corrected = X;
    corrected(replaced) = replacement(replaced);

    info = struct();
    info.Method = options.Method;
    info.Original = X;
    info.Corrected = corrected;
    info.Flagged = flagged;
    info.Replaced = replaced;
    info.Review = review;
    info.ReplacementValue = replacement;
    info.Donor = donor;
    info.DonorCount = donorCount;
    info.Limit = limit;
    info.Score = score;
    info.Scale = scale;
    info.Offset = offset;
    info.Scans = scanTable(ids, labels(groupOf), rowMethod, scale, offset, noiseRatio, ...
        flagged, replaced, review, mismatch, groupReason, events, options.DetectOnly);
    info.Events = eventTable(events, ids, labels(groupOf), axis, options.DetectOnly);
    info.Changes = changeTable(X, flagged, replaced, replacement, donor, ids, axis);
    info.Thresholds = struct('Threshold', options.Threshold, ...
        'SupportThreshold', options.Threshold / 2, 'Gain', options.Gain, ...
        'ReadVariance', options.ReadVariance, 'ReadNoise', options.ReadNoise, ...
        'NoiseSource', options.NoiseSource, 'Width', options.Width, ...
        'MaxEventWidth', options.MaxEventWidth, 'MaxNoiseRatio', options.MaxNoiseRatio, ...
        'MaxFlagFraction', options.MaxFlagFraction, 'Offset', options.Offset, ...
        'SaturationLevel', options.SaturationLevel, 'SigNu', options.SigNu, ...
        'DetectOnly', options.DetectOnly);
    info.Aggregate = aggregate;
    info.AggregateGroups = labels;
    info.XAxis = axis;

    Z = corrected;
    if ~isempty(source)
        Z = source.withX(corrected);
    end
end

% ---------------------------------------------------------------------------
% Inputs
% ---------------------------------------------------------------------------

function [X, source, axis, groups] = unwrapInput(X, groups)
    source = [];
    axis = [];
    if isa(X, 'patworks.SpectralData')
        source = X;
        axis = X.Axis;
        if (ischar(groups) && isrow(groups)) || (isstring(groups) && isscalar(groups))
            names = string(X.Samples.Properties.VariableNames);
            if any(names == string(groups))
                groups = X.Samples.(char(groups));
            end
        end
        X = X.X;
    end
    if ~isnumeric(X) || ~ismatrix(X) || ~isreal(X) || issparse(X) || isempty(X)
        error('patworks:preprocessing:CosmicRayInput', ...
            'X must be a nonempty real numeric matrix (acquisitions in rows) or a SpectralData.');
    end
    X = double(X);
    if ~all(isfinite(X), 'all')
        error('patworks:preprocessing:CosmicRayNonFinite', ...
            'X contains NaN or Inf (dropouts). Remove or impute those channels first.');
    end
    if size(X, 2) < 3
        error('patworks:preprocessing:CosmicRayChannels', ...
            'At least 3 channels are needed to compare acquisitions.');
    end
end

function axis = resolveAxis(given, axis, p)
    if ~isempty(given)
        if ~isnumeric(given) || ~isreal(given) || ~isvector(given) || numel(given) ~= p || ...
                ~all(isfinite(given))
            error('patworks:preprocessing:CosmicRayAxis', ...
                'XAxis must be a finite numeric vector with one value per channel (%d).', p);
        end
        given = reshape(double(given), 1, []);
        if ~isempty(axis) && max(abs(given - axis)) > 1e-9 * max(1, max(abs(axis)))
            error('patworks:preprocessing:CosmicRayAxis', ...
                'XAxis differs from the axis of the SpectralData input; align the spectra first.');
        end
        axis = given;
    end
    if isempty(axis)
        axis = 1:p;
    end
end

function [labels, index] = groupIndex(groups, n)
    bad = false;
    if isnumeric(groups) || islogical(groups)
        values = double(groups(:));
        if ~isreal(groups) || numel(values) ~= n || ~all(isfinite(values))
            bad = true;
        else
            [distinct, ~, index] = unique(values);
            labels = string(distinct);
        end
    elseif isstring(groups) || iscellstr(groups) || ischar(groups) || iscategorical(groups)
        if ischar(groups)
            text = string(cellstr(groups));
        else
            text = string(groups(:));
        end
        if numel(text) ~= n || any(ismissing(text)) || any(strlength(text) == 0)
            bad = true;
        else
            [labels, ~, index] = unique(text);
        end
    else
        bad = true;
    end
    if bad
        error('patworks:preprocessing:CosmicRayGroups', ...
            'Give one finite or nonempty acquisition-group ID per row of X (%d).', n);
    end
    labels = reshape(labels, [], 1);
    index = reshape(index, [], 1);
end

function [ids, key] = scanIds(given, n)
    % IDS as text for the tables; KEY orders the rows of a group: the row
    % number for default IDs, the value for numeric IDs, else the text.
    if isempty(given)
        ids = string((1:n).');
        key = (1:n).';
        return
    end
    ids = strings(0, 1);
    key = [];
    if ischar(given)
        ids = string(cellstr(given));
    elseif isstring(given) || iscellstr(given) || iscategorical(given)
        ids = string(given(:));
    elseif isnumeric(given) && isreal(given)
        ids = string(given(:));
        key = double(given(:));
    end
    if numel(ids) ~= n || any(ismissing(ids)) || numel(unique(ids)) ~= n
        error('patworks:preprocessing:CosmicRayScanIDs', ...
            'ScanIDs must give %d unique, nonmissing IDs, one per row of X.', n);
    end
    ids = reshape(ids, [], 1);
    if isempty(key)
        key = ids;
    end
end

function opts = resolveNoise(opts)
    % One gain and one read-noise variance for every method. ReadVariance,
    % ReadNoise (its square root) and SigNu (its UBS name) are one term;
    % NoiseModel (from estimateDetectorNoise) sets Gain and ReadVariance.
    names = ["ReadVariance", "ReadNoise", "SigNu"];
    given = names(arrayfun(@(name) isfield(opts, name), names));
    if numel(given) > 1
        error('patworks:preprocessing:CosmicRayNoiseConflict', ...
            '%s give the same read-noise term; give only one of them.', strjoin(given, " and "));
    end
    source = "options";
    gain = 1;
    readVariance = 0;
    if isfield(opts, 'Gain')
        gain = opts.Gain;
    end
    if isfield(opts, 'ReadVariance')
        readVariance = opts.ReadVariance;
    elseif isfield(opts, 'ReadNoise')
        readVariance = opts.ReadNoise^2;
    elseif isfield(opts, 'SigNu')
        readVariance = opts.SigNu;
    end
    if isfield(opts, 'NoiseModel')
        [modelGain, modelVariance, method] = noiseModelTerms(opts.NoiseModel);
        conflict = given;
        if ~isnan(modelGain) && isfield(opts, 'Gain')
            conflict = ["Gain", conflict];
        end
        if ~isempty(conflict)
            error('patworks:preprocessing:CosmicRayNoiseConflict', ...
                'NoiseModel already sets %s; give either NoiseModel or the option.', ...
                strjoin(conflict, " and "));
        end
        if ~isnan(modelGain)
            gain = modelGain;
        end
        readVariance = modelVariance;
        source = "NoiseModel (" + method + ")";
    end
    opts.Gain = gain;
    opts.ReadVariance = readVariance;
    opts.ReadNoise = sqrt(readVariance);
    opts.SigNu = readVariance;
    opts.NoiseSource = source;
end

function [gain, readVariance, method] = noiseModelTerms(model)
    gain = NaN;
    readVariance = NaN;
    ok = isfield(model, 'Gain') && isfield(model, 'ReadVariance') && ...
        isnumeric(model.Gain) && isscalar(model.Gain) && isreal(model.Gain) && ...
        isnumeric(model.ReadVariance) && isscalar(model.ReadVariance) && isreal(model.ReadVariance);
    if ok
        gain = double(model.Gain);
        readVariance = double(model.ReadVariance);
        ok = (isnan(gain) || (isfinite(gain) && gain > 0)) && ...
            isfinite(readVariance) && readVariance >= 0;
    end
    if ~ok
        error('patworks:preprocessing:CosmicRayNoiseModel', ...
            ['NoiseModel must be a struct from estimateDetectorNoise with a positive (or NaN) ' ...
            'Gain and a finite, nonnegative ReadVariance; fix a negative fitted ReadVariance ' ...
            'from darks.']);
    end
    method = "estimate";
    if isfield(model, 'Method') && (isstring(model.Method) || ischar(model.Method))
        method = string(model.Method);
    end
end

function method = resolveMethod(requested, m, label)
    if m == 1
        method = "none";
        return
    end
    method = requested;
    if requested == "auto"
        method = "replicates";
        if m == 2
            method = "pair";
        end
    elseif any(requested == ["pair", "ubs"]) && m ~= 2
        error('patworks:preprocessing:CosmicRayGroupSize', ...
            'Method="%s" needs groups of two acquisitions; group "%s" has %d.', requested, label, m);
    elseif requested == "replicates" && m < 3
        error('patworks:preprocessing:CosmicRayGroupSize', ...
            'Method="replicates" needs at least three acquisitions; group "%s" has %d.', label, m);
    end
end

% ---------------------------------------------------------------------------
% Methods
% ---------------------------------------------------------------------------

function part = pairGroup(X, saturated, rows, opts)
    % Two acquisitions A (rows(1)) and B (rows(2)): A = c*B + o.
    p = size(X, 2);
    part = emptyPart(2, p);
    A = X(rows(1), :);
    B = X(rows(2), :);
    usable = ~saturated(rows(1), :) & ~saturated(rows(2), :);
    if nnz(usable) < 3
        part.GroupReason = "TooFewChannels";
        return
    end
    [c1, o1, ok1] = robustLine(A, B, 1, usable, opts);
    [c2, o2, ok2] = robustLine(B, A, 1, usable, opts);
    if ~(ok1 && ok2 && c1 > 0 && c2 > 0)
        part.GroupReason = "ScaleNotPositive";
        return
    end
    % Symmetric combination: swapping A and B gives (1/c, -o/c).
    c = sqrt(c1 / c2);
    o = 0;
    if opts.Offset
        o = (o1 - c * o2) / 2;
    end
    predictedA = c * B + o;        % B on the scale of A
    predictedB = (A - o) / c;      % A on the scale of B
    level = min(A, predictedA);
    sd = sqrt(noiseVariance(level, opts) + c^2 * noiseVariance((level - o) / c, opts));
    z = (A - predictedA) ./ sd;
    zu = z(usable);
    ratio = 1.482602218505602 * median(abs(zu - median(zu)));
    fraction = mean(abs(zu) > opts.Threshold);
    mismatch = ratio > opts.MaxNoiseRatio || fraction > opts.MaxFlagFraction;

    part.Score = [z; -z];
    part.Limit = [predictedA + opts.Threshold * sd; predictedB + opts.Threshold * sd / c];
    part.Scale = [c; 1 / c];
    part.Offset = [o; -o / c];
    part.NoiseRatio = [ratio; ratio];
    part.Mismatch = [mismatch; mismatch];
    candidates = [predictedA; predictedB];

    found = cell(2, 1);
    masks = false(2, p);
    [found{1}, masks(1, :)] = detectEvents(z, opts);
    [found{2}, masks(2, :)] = detectEvents(-z, opts);
    for k = 1:2
        d = 3 - k;
        ev = found{k};
        for e = 1:numel(ev.First)
            lo = max(1, ev.First(e) - opts.Width);
            hi = min(p, ev.Last(e) + opts.Width);
            span = lo:hi;
            why = "";
            if mismatch
                why = "GlobalMismatch";
            elseif ev.Width(e) > opts.MaxEventWidth
                why = "BroadEvent";
            elseif any(masks(d, span))
                why = "DonorFlagged";
            elseif any(saturated(rows(d), span))
                why = "DonorSaturated";
            end
            donorText = "";
            if why == ""
                part.Flag(k, span) = true;
                part.Replacement(k, span) = candidates(k, span);
                part.Donor(k, span) = rows(d);
                part.DonorCount(k, span) = 1;
                donorText = string(rows(d));
            else
                part.Review(k, ev.First(e):ev.Last(e)) = true;
            end
            part.Events = [part.Events, eventRecord(rows(k), "pair", ev.First(e), ev.Last(e), ...
                ev.Peak(e), ev.PeakScore(e), lo, hi, why, donorText)];
        end
    end
end

function part = replicateGroup(X, saturated, rows, opts)
    % Three or more acquisitions: each row against the median of its peers.
    G = X(rows, :);
    S = saturated(rows, :);
    [m, p] = size(G);
    part = emptyPart(m, p);
    usable = ~any(S, 1);
    if nnz(usable) < 3
        part.GroupReason = "TooFewChannels";
        return
    end
    reference = median(G, 1);
    c = zeros(m, 1);
    o = zeros(m, 1);
    ok = false(m, 1);
    for k = 1:m
        [c(k), o(k), ok(k)] = robustLine(G(k, :), reference, medianFactor(m), usable, opts);
    end
    if ~all(ok & c > 0)
        part.GroupReason = "ScaleNotPositive";
        return
    end
    U = (G - o) ./ c;              % every row on the reference scale
    found = cell(m, 1);
    masks = false(m, p);
    mismatch = false(m, 1);
    for k = 1:m
        peers = [1:k - 1, k + 1:m];
        peer = median(U(peers, :), 1);
        level = min(U(k, :), peer);
        ownVariance = noiseVariance(c(k) * level + o(k), opts) / c(k)^2;
        peerVariance = zeros(1, p);
        for j = peers
            peerVariance = peerVariance + noiseVariance(c(j) * level + o(j), opts) / c(j)^2;
        end
        peerVariance = medianFactor(m - 1) * peerVariance / numel(peers);
        sd = sqrt(ownVariance + peerVariance);
        z = (U(k, :) - peer) ./ sd;
        part.Score(k, :) = z;
        part.Limit(k, :) = c(k) * (peer + opts.Threshold * sd) + o(k);
        zu = z(usable);
        part.NoiseRatio(k) = 1.482602218505602 * median(abs(zu - median(zu)));
        mismatch(k) = part.NoiseRatio(k) > opts.MaxNoiseRatio || ...
            mean(abs(zu) > opts.Threshold) > opts.MaxFlagFraction;
        [found{k}, masks(k, :)] = detectEvents(z, opts);
    end
    part.Scale = c;
    part.Offset = o;
    part.Mismatch = mismatch;

    excluded = masks | S | repmat(mismatch, 1, p);
    for k = 1:m
        peers = [1:k - 1, k + 1:m];
        ev = found{k};
        for e = 1:numel(ev.First)
            lo = max(1, ev.First(e) - opts.Width);
            hi = min(p, ev.Last(e) + opts.Width);
            span = lo:hi;
            clean = ~excluded(peers, span);
            why = "";
            if mismatch(k)
                why = "GlobalMismatch";
            elseif ev.Width(e) > opts.MaxEventWidth
                why = "BroadEvent";
            elseif any(~any(clean, 1))
                why = "NoCleanDonor";
            end
            donorText = "";
            if why == ""
                used = false(1, numel(peers));
                for t = 1:numel(span)
                    take = clean(:, t).';
                    use = peers(take);
                    part.Replacement(k, span(t)) = c(k) * median(U(use, span(t))) + o(k);
                    part.Donor(k, span(t)) = rows(use(1));
                    part.DonorCount(k, span(t)) = numel(use);
                    used = used | take;
                end
                part.Flag(k, span) = true;
                donorText = strjoin(string(rows(peers(used))).', ",");
            else
                part.Review(k, ev.First(e):ev.Last(e)) = true;
            end
            part.Events = [part.Events, eventRecord(rows(k), "replicates", ev.First(e), ...
                ev.Last(e), ev.Peak(e), ev.PeakScore(e), lo, hi, why, donorText)];
        end
    end
end

function part = ubsGroup(X, saturated, rows, opts)
    % The owner's upper-bound-spectrum rule, both directions from the originals.
    % Threshold, Width and MaxEventWidth do not apply (the historical rule
    % has its own 3.5 factor and replaces exactly the flagged channels); the
    % one safeguard added is that a saturated donor channel is never used:
    % such an event goes to review with reason DonorSaturated.
    p = size(X, 2);
    part = emptyPart(2, p);
    for k = 1:2
        d = 3 - k;
        A = X(rows(k), :);
        B = X(rows(d), :);
        c = ubsScale(A, B);
        cB = c * B;
        argument = opts.Gain * min(A, cB) + opts.SigNu;
        if any(argument < 0)
            error('patworks:preprocessing:CosmicRayNegativeVariance', ...
                ['Method="ubs" needs Gain*min(A, c*B) + SigNu >= 0 on every channel ' ...
                '(negative dark-corrected values); raise SigNu or use Method="pair".']);
        end
        upper = cB + 3.5 * sqrt(argument);
        flag = A > upper;
        part.Limit(k, :) = upper;
        part.Scale(k) = c;
        part.Offset(k) = 0;
        [first, last] = runsOf(flag);
        for e = 1:numel(first)
            span = first(e):last(e);
            [~, at] = max(A(span) - upper(span));
            why = "";
            donorText = string(rows(d));
            if any(saturated(rows(d), span))
                why = "DonorSaturated";
                donorText = "";
                part.Review(k, span) = true;
            else
                part.Flag(k, span) = true;
                part.Replacement(k, span) = cB(span);
                part.Donor(k, span) = rows(d);
                part.DonorCount(k, span) = 1;
            end
            part.Events = [part.Events, eventRecord(rows(k), "ubs", first(e), last(e), ...
                first(e) + at - 1, NaN, first(e), last(e), why, donorText)];
        end
    end
end

function c = ubsScale(A, B)
    % Exact minimiser of the legacy UBS objective on [0, 1] (ties: largest c).
    p = numel(A);
    aa = sum(A .* A);
    ab = sum(A .* B);
    bb = sum(B .* B);
    % lsqnonneg(A', B'): x >= 0 minimising ||A'*x - B'||; P is its squared residual.
    x = 0;
    if aa > 0
        x = max(0, ab / aa);
    end
    penalty = sum((B - x * A).^2);
    candidates = [0, 1];
    if bb > 0
        candidates(end + 1) = min(max(ab / bb, 0), 1);
    end
    nonzero = B ~= 0;
    breaks = A(nonzero) ./ B(nonzero);
    breaks = reshape(unique(breaks(breaks >= 0 & breaks <= 1)), 1, []);
    side = 1e-9;
    candidates = [candidates, breaks, min(max(breaks - side, 0), 1), min(max(breaks + side, 0), 1)];
    candidates = flip(unique(candidates));
    values = zeros(size(candidates));
    block = 256;
    for first = 1:block:numel(candidates)
        index = first:min(first + block - 1, numel(candidates));
        residual = A(:) - B(:) * candidates(index);
        positive = sum(residual > 0, 1);
        penalized = positive < 0.45 * p | positive > 0.55 * p;
        values(index) = sum(residual.^2, 1) + penalty * penalized;
    end
    [~, best] = min(values);
    c = candidates(best);
end

% ---------------------------------------------------------------------------
% Shared numerics
% ---------------------------------------------------------------------------

function v = noiseVariance(level, opts)
    % Shot noise (Gain counts per electron) plus read noise, floor one electron.
    v = max(opts.Gain * max(level, 0) + opts.ReadVariance, opts.Gain^2);
end

function f = medianFactor(m)
    % Variance of a median of m values relative to one value.
    if m <= 1
        f = 1;
    elseif m == 2
        f = 0.5;
    else
        f = pi / (2 * m);
    end
end

function [c, o, ok] = robustLine(y, x, factor, usable, opts)
    % y = c*x + o by IRLS with Tukey bisquare weights on residuals
    % studentized by the noise model; x carries FACTOR times the model noise.
    y = y(usable);
    x = x(usable);
    positive = x > 0 & y > 0;
    c = 1;
    if any(positive)
        c = median(y(positive) ./ x(positive));
        if ~isfinite(c) || c <= 0
            c = 1;
        end
    end
    o = 0;
    if opts.Offset
        o = median(y - c * x);
    end
    ok = false;
    for iteration = 1:100
        fitted = c * x + o;
        v = noiseVariance(fitted, opts) + c^2 * factor * noiseVariance(x, opts);
        e = (y - fitted) ./ sqrt(v);
        sigma = 1.482602218505602 * median(abs(e));
        if sigma > 0
            u = e / (4.685 * sigma);
            w = (1 - u.^2).^2 .* (abs(u) < 1);
        else
            w = double(e == 0);
        end
        q = w ./ v;
        sxx = sum(q .* x .* x);
        sx = sum(q .* x);
        s1 = sum(q);
        sxy = sum(q .* x .* y);
        sy = sum(q .* y);
        if ~(sxx > 0)
            return
        end
        cNew = sxy / sxx;
        oNew = 0;
        if opts.Offset
            M = [sxx, sx; sx, s1];
            if rcond(M) > 1e-12
                solution = M \ [sxy; sy];
                cNew = solution(1);
                oNew = solution(2);
            end
        end
        done = abs(cNew - c) <= 1e-12 * max(1, abs(c)) && abs(oNew - o) <= 1e-12 * max(1, abs(o));
        c = cNew;
        o = oNew;
        if done
            break
        end
    end
    ok = isfinite(c) && isfinite(o);
end

function [ev, mask] = detectEvents(z, opts)
    % Runs of z > Threshold/2 that contain a channel with z > Threshold; MASK
    % marks every event dilated by Width.
    p = numel(z);
    core = z > opts.Threshold;
    [first, last] = runsOf(z > opts.Threshold / 2);
    keep = false(size(first));
    for k = 1:numel(first)
        keep(k) = any(core(first(k):last(k)));
    end
    first = first(keep);
    last = last(keep);
    ev = struct('First', first, 'Last', last, 'Width', last - first + 1, ...
        'Peak', zeros(size(first)), 'PeakScore', zeros(size(first)));
    mask = false(1, p);
    for k = 1:numel(first)
        [ev.PeakScore(k), at] = max(z(first(k):last(k)));
        ev.Peak(k) = first(k) + at - 1;
        mask(max(1, first(k) - opts.Width):min(p, last(k) + opts.Width)) = true;
    end
end

function [first, last] = runsOf(mask)
    step = diff([false, reshape(mask, 1, []), false]);
    first = reshape(find(step == 1), [], 1);
    last = reshape(find(step == -1) - 1, [], 1);
end

% ---------------------------------------------------------------------------
% Results
% ---------------------------------------------------------------------------

function part = emptyPart(m, p)
    part = struct('Flag', false(m, p), 'Review', false(m, p), 'Donor', zeros(m, p), ...
        'DonorCount', zeros(m, p), 'Replacement', NaN(m, p), 'Limit', NaN(m, p), ...
        'Score', NaN(m, p), 'Scale', NaN(m, 1), 'Offset', NaN(m, 1), ...
        'NoiseRatio', NaN(m, 1), 'Mismatch', false(m, 1), 'GroupReason', "", ...
        'Events', emptyEvents());
end

function e = emptyEvents()
    e = struct('Row', {}, 'Method', {}, 'FirstChannel', {}, 'LastChannel', {}, ...
        'PeakChannel', {}, 'PeakScore', {}, 'RepairFirst', {}, 'RepairLast', {}, ...
        'Reason', {}, 'DonorRows', {});
end

function e = eventRecord(row, method, first, last, peak, peakScore, repairFirst, repairLast, reason, donors)
    e = struct('Row', row, 'Method', method, 'FirstChannel', first, 'LastChannel', last, ...
        'PeakChannel', peak, 'PeakScore', peakScore, 'RepairFirst', repairFirst, ...
        'RepairLast', repairLast, 'Reason', reason, 'DonorRows', donors);
end

function T = eventTable(events, ids, groupOfRow, axis, detectOnly)
    OriginalRow = column([events.Row]);
    Method = column(string([events.Method]));
    FirstChannel = column([events.FirstChannel]);
    LastChannel = column([events.LastChannel]);
    Width = LastChannel - FirstChannel + 1;
    PeakChannel = column([events.PeakChannel]);
    PeakAxis = column(axis(PeakChannel));
    PeakScore = column([events.PeakScore]);
    RepairFirst = column([events.RepairFirst]);
    RepairLast = column([events.RepairLast]);
    Reason = column(string([events.Reason]));
    DonorRows = column(string([events.DonorRows]));
    Action = repmat("review", numel(OriginalRow), 1);
    if detectOnly
        Action(Reason == "") = "flagged";
    else
        Action(Reason == "") = "replaced";
    end
    ScanID = column(ids(OriginalRow));
    Group = column(groupOfRow(OriginalRow));
    T = table(OriginalRow, ScanID, Group, Method, FirstChannel, LastChannel, Width, PeakChannel, ...
        PeakAxis, PeakScore, RepairFirst, RepairLast, Action, Reason, DonorRows);
end

function T = scanTable(ids, groupOfRow, method, scale, offset, noiseRatio, flagged, ...
        replaced, review, mismatch, groupReason, events, detectOnly)
    n = numel(ids);
    OriginalRow = (1:n).';
    NumFlagged = sum(flagged, 2);
    NumReplaced = sum(replaced, 2);
    NumReview = sum(review, 2);
    Disposition = repmat("unchanged", n, 1);
    Reason = strings(n, 1);
    eventRows = [events.Row];
    eventReasons = string([events.Reason]);
    for k = 1:n
        reasons = unique(eventReasons(eventRows == k & eventReasons ~= ""));
        if method(k) == "none"
            Disposition(k) = "incomplete";
            Reason(k) = "IncompleteGroup";
        elseif groupReason(k) ~= ""
            Disposition(k) = "review";
            Reason(k) = groupReason(k);
        elseif mismatch(k)
            Disposition(k) = "review";
            Reason(k) = "GlobalMismatch";
        elseif ~isempty(reasons)
            Disposition(k) = "review";
            Reason(k) = strjoin(reasons, ",");
        elseif NumFlagged(k) > 0 && detectOnly
            Disposition(k) = "flagged";
        elseif NumFlagged(k) > 0
            Disposition(k) = "corrected";
        end
    end
    ScanID = ids;
    Group = column(groupOfRow);
    Method = method;
    Scale = scale;
    Offset = offset;
    NoiseRatio = noiseRatio;
    T = table(OriginalRow, ScanID, Group, Method, Scale, Offset, NoiseRatio, NumFlagged, ...
        NumReplaced, NumReview, Disposition, Reason);
end

function T = changeTable(X, flagged, replaced, replacement, donor, ids, axis)
    [channel, row] = find(flagged.');
    index = sub2ind(size(X), row, channel);
    OriginalRow = column(row);
    ScanID = column(ids(OriginalRow));
    Channel = column(channel);
    Axis = column(axis(Channel));
    Original = column(X(index));
    Replacement = column(replacement(index));
    Donor = column(donor(index));
    Replaced = column(replaced(index));
    T = table(OriginalRow, ScanID, Channel, Axis, Original, Replacement, Donor, Replaced);
end

function v = column(v)
    v = reshape(v, [], 1);
end
