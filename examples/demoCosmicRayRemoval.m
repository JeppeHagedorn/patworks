function result = demoCosmicRayRemoval(options)
    %demoCosmicRayRemoval - Repair cosmic rays by comparing repeat Raman acquisitions
    %   RESULT = demoCosmicRayRemoval simulates Raman acquisitions of one
    %   stable material on 701 channels (400-1800 cm^-1, 2 cm^-1 apart) in
    %   dark-corrected detector counts: a fluorescence background of
    %   5000-7500 counts, five Lorentzian bands, one of them narrow (HWHM
    %   2 cm^-1, one channel, at 1000 cm^-1), shot noise (variance equal to
    %   the counts: gain 1 count per photoelectron) and a read noise of
    %   5 counts SD. They come in groups of repeat acquisitions:
    %
    %       P1 - a pair: single- and three-channel cosmic rays, and a band at
    %            1300 cm^-1 in the first acquisition only (a transient band)
    %       P2 - a pair at 95 % laser power in the second acquisition, with
    %            cosmic rays in both acquisitions two channels apart
    %       T1 - three acquisitions: a hit at the same channel in two of
    %            them, a three-channel hit and the transient band in one
    %       G0, G1 - clean pairs, at equal power and with the first
    %            acquisition at 108 % power (a global gain change)
    %
    %   Step 1 shows a pair and its difference, step 2 what Method="pair"
    %   repairs and what it sends to review, step 3 Method="replicates" on
    %   the triple, step 4 the single-spectrum HampelFilter clipping the
    %   narrow band, and step 5 the owner's historical Method="ubs" under a
    %   global gain change. Because the spike-free acquisitions are known,
    %   RESULT.Metrics counts injected events repaired and reviewed, false
    %   replacements (changed channels farther than one channel from an
    %   injected spike) and the change of the narrow band's apex.
    %
    %   SigNu of Method="ubs" is the detector read-out noise VARIANCE in
    %   counts^2: 25 for the simulated read noise of 5 counts SD.
    %
    %   RESULT = demoCosmicRayRemoval(Visible="off") hides figures and
    %   CreateFigures=false returns the numbers without graphics. RESULT
    %   holds Figures, Metrics, Data (the simulated acquisitions), PairInfo,
    %   ReplicateInfo, UBSInfo and GainPairInfo (the INFO outputs).
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.preprocessing.removeCosmicRays,
    %       patworks.preprocessing.HampelFilter, demoLocalSpectralPreprocessing
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.CreateFigures (1,1) logical = true
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    mode = options.PauseBetweenSteps;
    figures = gobjects(1,0);

    demoSupport.reviewStep(mode,1,"Compare two acquisitions of the same material", ...
        "Two back-to-back acquisitions of pair P1. Overlaid they look the same; their difference shows the shot noise, which grows with the counts, a few sharp positive spikes in one acquisition or the other, and a broader positive feature near 1300 cm^-1 in the first acquisition only. Which of these are cosmic rays?");
    % @demo 1
    d = simulateAcquisitions(2024);
    X = d.X;              % dark-corrected counts, one acquisition per row
    shift = d.Shift;      % Raman shift, cm^-1
    group = d.Group;      % acquisition group of each row
    difference = X(1, :) - X(2, :);
    % @end
    demoSupport.observe(mode,table(group, d.Power, d.Description, ...
        'VariableNames', ["Group", "RelativePower", "Content"]));
    if options.CreateFigures
        pairFigure = drawPair(d, difference, options.Visible);
        figures(end+1) = pairFigure;
        demoSupport.observe(mode,pairFigure);
    end

    demoSupport.reviewStep(mode,2,"Method=""pair"": repair narrow excursions, review the rest", ...
        "Each pair gets a robust gain and offset and a noise model from the counts (Gain, ReadNoise). A run of standardized excess above 5 is a cosmic ray when it is at most 5 channels wide and the other acquisition is clean there; it is then replaced from the other acquisition. The transient band is too wide and goes to review. In P2 the hits in the two acquisitions are two channels apart, so neither can serve as the donor of the other: both go to review.");
    pairs = ismember(group, ["P1", "P2"]);
    % @demo 2
    [pairCorrected, pairInfo] = patworks.preprocessing.removeCosmicRays(X(pairs, :), group(pairs), ...
        Method="pair", Gain=1, ReadNoise=5, XAxis=shift);
    pairEvents = pairInfo.Events(:, ["Group", "OriginalRow", "PeakAxis", "Width", "Action", "Reason"]);
    % @end
    demoSupport.observe(mode,pairEvents);
    pairScore = scoreRepairs(d, pairs, pairCorrected, pairInfo);
    demoSupport.observe(mode,pairScore);
    if options.CreateFigures
        repairFigure = drawRepairs(d, find(pairs, 1), pairCorrected(1, :), pairInfo.Replaced(1, :), ...
            pairInfo.Review(1, :), "P1, acquisition 1: Method=""pair""", options.Visible);
        figures(end+1) = repairFigure;
        demoSupport.observe(mode,repairFigure);
    end

    demoSupport.reviewStep(mode,3,"Method=""replicates"": three acquisitions", ...
        "Each acquisition is compared with the median of the other two. A hit at the same channel of two acquisitions, which a pair could not tell from a band, is now found in both and repaired from the clean third. The transient band in acquisition 2 is again reviewed, not removed.");
    triple = group == "T1";
    % @demo 3
    [tripleCorrected, replicateInfo] = patworks.preprocessing.removeCosmicRays(X(triple, :), group(triple), ...
        Method="replicates", Gain=1, ReadNoise=5, XAxis=shift);
    tripleEvents = replicateInfo.Events(:, ["OriginalRow", "PeakAxis", "Width", "Action", "Reason", "DonorRows"]);
    % @end
    demoSupport.observe(mode,tripleEvents);
    tripleScore = scoreRepairs(d, triple, tripleCorrected, replicateInfo);
    demoSupport.observe(mode,tripleScore);
    if options.CreateFigures
        tripleFigure = drawTriple(d, triple, tripleCorrected, replicateInfo, options.Visible);
        figures(end+1) = tripleFigure;
        demoSupport.observe(mode,tripleFigure);
    end

    demoSupport.reviewStep(mode,4,"The single-spectrum alternative: HampelFilter", ...
        "HampelFilter looks along one spectrum and replaces a value that is more than 3 robust SD from the median of its 7-channel window. It needs no repeat, and it finds every injected spike, but it cannot tell a cosmic ray from a narrow genuine band: the apex of the 1000 cm^-1 band is cut down to the window median. It also changes about 30 clean channels per acquisition, mostly in the background, where the spread of 7 noisy channels often underestimates the noise.");
    repeats = pairs | triple;
    % @demo 4
    hampelFit = fit(patworks.preprocessing.HampelFilter(Window=7, Threshold=3), X(repeats, :));
    [hampelCorrected, hampelDetails] = despike(hampelFit, X(repeats, :));
    % @end
    hampelScore = scoreHampel(d, repeats, hampelCorrected, hampelDetails.Replaced);
    demoSupport.observe(mode,hampelScore);
    if options.CreateFigures
        bandFigure = drawNarrowBand(d, hampelCorrected(1, :), hampelDetails.Replaced(1, :), ...
            pairCorrected(1, :), options.Visible);
        figures(end+1) = bandFigure;
        demoSupport.observe(mode,bandFigure);
    end

    demoSupport.reviewStep(mode,5,"Method=""ubs"" under a global gain change", ...
        "The owner's upper-bound-spectrum rule, kept as the historical reference: the donor is scaled by c in [0, 1] and a channel is replaced when A > cB + 3.5*sqrt(min(A, cB) + SigNu). SigNu is the detector read-out noise variance in counts^2: 25 for the 5-count read noise. On the clean pair at equal power the bound ignores the donor's noise and flags a few clean channels. When the first acquisition is 8 % brighter, c cannot exceed 1, so almost every channel of the brighter acquisition is flagged and replaced. Method=""pair"" fits the gain and flags nothing in either pair.");
    clean = ismember(group, ["G0", "G1"]);
    % @demo 5
    [~, ubsInfo] = patworks.preprocessing.removeCosmicRays(X(clean, :), group(clean), ...
        Method="ubs", SigNu=25, XAxis=shift);
    [~, gainPairInfo] = patworks.preprocessing.removeCosmicRays(X(clean, :), group(clean), ...
        Method="pair", Gain=1, ReadNoise=5, XAxis=shift);
    gainCheck = table(group(clean), d.Power(clean), ubsInfo.Scans.Scale, ubsInfo.Scans.NumFlagged, ...
        gainPairInfo.Scans.NumFlagged, 'VariableNames', ["Group", "RelativePower", "UBSScale", ...
        "UBSFlagged", "PairFlagged"]);
    % @end
    demoSupport.observe(mode,gainCheck);
    if options.CreateFigures
        ubsFigure = drawUBS(d, clean, ubsInfo, options.Visible);
        figures(end+1) = ubsFigure;
        demoSupport.observe(mode,ubsFigure);
    end

    metrics = struct('Channels', numel(shift), ...
        'PairSpikeEvents', pairScore.SpikeEvents, 'PairSpikesReplaced', pairScore.Replaced, ...
        'PairSpikesReviewed', pairScore.Reviewed, 'PairFalseReplacements', pairScore.FalseReplacements, ...
        'PairTransientBandReviewed', pairScore.TransientBandReviewed, ...
        'PairNarrowBandApexChange', pairScore.NarrowBandApexChange, ...
        'TripleSpikeEvents', tripleScore.SpikeEvents, 'TripleSpikesReplaced', tripleScore.Replaced, ...
        'TripleSpikesReviewed', tripleScore.Reviewed, 'TripleFalseReplacements', tripleScore.FalseReplacements, ...
        'TripleTransientBandReviewed', tripleScore.TransientBandReviewed, ...
        'TripleNarrowBandApexChange', tripleScore.NarrowBandApexChange, ...
        'HampelSpikeChannelsReplaced', hampelScore.SpikeChannelsReplaced, ...
        'HampelSpikeChannels', hampelScore.SpikeChannels, ...
        'HampelFalseReplacements', hampelScore.FalseReplacements, ...
        'HampelNarrowBandApexChange', hampelScore.NarrowBandApexChange, ...
        'HampelNarrowBandApexChangePercent', hampelScore.NarrowBandApexChangePercent, ...
        'UBSFlaggedEqualPower', sum(gainCheck.UBSFlagged(gainCheck.Group == "G0")), ...
        'UBSFlaggedGainChange', sum(gainCheck.UBSFlagged(gainCheck.Group == "G1")), ...
        'PairFlaggedGainChange', sum(gainCheck.PairFlagged(gainCheck.Group == "G1")));
    result = demoSupport.result(mfilename, figures, metrics, ...
        ['Simulated Raman acquisitions in counts (shot plus 5-count read noise). Comparing repeat acquisitions ' ...
        'repairs single- and multi-channel cosmic rays without touching the narrow band, and sends a band seen ' ...
        'in one acquisition only, and hits without a clean donor, to review. HampelFilter finds the spikes but ' ...
        'clips the narrow band and changes clean channels; the historical UBS rule flags nearly every channel ' ...
        'of the brighter acquisition after a gain change. SigNu is the read-out noise variance (25 counts^2).']);
    result.Data = d;
    result.PairInfo = pairInfo;
    result.ReplicateInfo = replicateInfo;
    result.UBSInfo = ubsInfo;
    result.GainPairInfo = gainPairInfo;
    if demoSupport.showSteps(mode)
        disp(result.Metrics);
    end
end

function d = simulateAcquisitions(seed)
    %simulateAcquisitions - Seeded Raman acquisitions (counts) with injected cosmic rays
    %   Expected counts are POWER times the material spectrum (plus the
    %   transient band where stated). Each acquisition adds shot noise of
    %   variance equal to the expected counts (gain 1) and read noise of
    %   5 counts SD, then is rounded to whole counts. Cosmic rays are then
    %   added; CLEAN keeps the acquisitions without them.
    shift = 400:2:1800;
    lorentz = @(height, centre, hwhm) height ./ (1 + ((shift - centre)/hwhm).^2);
    background = 5000 + 2500*exp(-(shift - 400)/700);
    narrowBand = lorentz(4000, 1000, 2);
    material = background + lorentz(2000, 830, 9) + narrowBand + lorentz(2500, 1180, 7) + ...
        lorentz(1500, 1450, 12) + lorentz(4000, 1600, 10);
    transient = lorentz(1500, 1300, 8);
    group = ["P1"; "P1"; "P2"; "P2"; "T1"; "T1"; "T1"; "G0"; "G0"; "G1"; "G1"];
    power = [1; 1; 1; 0.95; 1; 1; 1; 1; 1; 1.08; 1];
    hasTransient = false(numel(group), 1);
    hasTransient([1 6]) = true;
    expected = power .* material + hasTransient .* transient;

    stream = RandStream("mt19937ar", "Seed", seed);
    p = numel(shift);
    draws = normalDraws(stream, numel(group), 2*p);
    clean = round(expected + sqrt(expected) .* draws(:, 1:p) + 5*draws(:, p + 1:end));

    spikes = zeros(size(clean));
    spikes = addHit(spikes, shift, 1, 700, 5000);
    spikes = addHit(spikes, shift, 1, 1400, [1800 4500 2200]);
    spikes = addHit(spikes, shift, 2, 1520, 3000);
    spikes = addHit(spikes, shift, 3, 1100, 4000);
    spikes = addHit(spikes, shift, 4, 1102, 3500);
    spikes = addHit(spikes, shift, 5, 640, 6000);
    spikes = addHit(spikes, shift, 6, 1250, 2500);
    spikes = addHit(spikes, shift, 7, 1250, 2500);
    spikes = addHit(spikes, shift, 7, 1700, [1600 3800 1600]);

    description = ["single and 3-channel hits, transient band"; "single hit"; ...
        "single hit"; "single hit 2 channels away, 95 % power"; ...
        "single hit"; "hit shared with acquisition 3, transient band"; "shared hit, 3-channel hit"; ...
        "clean"; "clean"; "clean, 108 % power"; "clean"];
    d = struct('Shift', shift, 'X', clean + spikes, 'Clean', clean, 'SpikeMask', spikes > 0, ...
        'Group', group, 'Power', power, 'HasTransient', hasTransient, 'Description', description, ...
        'Expected', expected, 'NarrowBandChannel', find(shift == 1000), ...
        'NarrowBandHeight', max(narrowBand), 'TransientChannels', find(transient > 0.1*max(transient)));
end

function spikes = addHit(spikes, shift, acquisition, at, heights)
    %addHit - Add a cosmic ray of HEIGHTS (counts) to ACQUISITION from the channel at shift AT
    first = find(shift == at);
    spikes(acquisition, first:first + numel(heights) - 1) = ...
        spikes(acquisition, first:first + numel(heights) - 1) + heights;
end

function z = normalDraws(stream, numRows, numColumns)
    %normalDraws - Standard normal draws by inverting uniform draws of STREAM
    %   Base MATLAB; the inversion makes the draws reproducible outside
    %   MATLAB from the same Mersenne twister seed.
    z = sqrt(2)*erfinv(2*rand(stream, numRows, numColumns) - 1);
end

function near = nearSpike(mask)
    %nearSpike - Injected spike channels and one channel on each side (the repair Width)
    near = mask | [false(size(mask, 1), 1), mask(:, 1:end - 1)] | [mask(:, 2:end), false(size(mask, 1), 1)];
end

function score = scoreRepairs(d, rows, corrected, info)
    %scoreRepairs - Injected events replaced or reviewed, false replacements, apex change
    mask = d.SpikeMask(rows, :);
    numEvents = 0;
    numReplaced = 0;
    numReviewed = 0;
    for k = 1:size(mask, 1)
        edges = diff([false, mask(k, :), false]);
        first = find(edges == 1);
        last = find(edges == -1) - 1;
        for e = 1:numel(first)
            span = first(e):last(e);
            numEvents = numEvents + 1;
            numReplaced = numReplaced + all(info.Replaced(k, span));
            numReviewed = numReviewed + any(info.Review(k, span));
        end
    end
    transientRows = d.HasTransient(rows);
    transientReviewed = all(any(info.Review(transientRows, d.TransientChannels), 2));
    apex = d.NarrowBandChannel;
    score = table(numEvents, numReplaced, numReviewed, nnz(info.Replaced & ~nearSpike(mask)), ...
        transientReviewed, max(abs(corrected(:, apex) - d.Clean(rows, apex))), ...
        'VariableNames', ["SpikeEvents", "Replaced", "Reviewed", "FalseReplacements", ...
        "TransientBandReviewed", "NarrowBandApexChange"]);
end

function score = scoreHampel(d, rows, corrected, replaced)
    %scoreHampel - Spike channels caught, clean channels changed and the apex change of HampelFilter
    mask = d.SpikeMask(rows, :);
    apex = d.NarrowBandChannel;
    change = mean(corrected(:, apex) - d.Clean(rows, apex));
    score = table(nnz(replaced & mask), nnz(mask), nnz(replaced & ~nearSpike(mask)), change, ...
        100*change/d.NarrowBandHeight, 'VariableNames', ["SpikeChannelsReplaced", "SpikeChannels", ...
        "FalseReplacements", "NarrowBandApexChange", "NarrowBandApexChangePercent"]);
end

function ax = spectrumAxes(parent)
    %spectrumAxes - Held axes for a spectral tile
    ax = nexttile(parent);
    hold(ax, 'on');
end

function finishSpectrum(ax, heading, detail, yText)
    %finishSpectrum - House style, legend and labels of a spectral panel
    patworks.plotting.internal.styleAxes(ax, Mode="spectral");
    patworks.plotting.internal.enableInteractiveLegend(legend(ax, 'Location', 'northeast'));
    patworks.plot.internal.finish(ax, heading, detail, "Raman shift (cm^-1)", yText);
end

function fig = drawPair(d, difference, visible)
    %drawPair - Pair P1 overlaid, and the difference of its two acquisitions
    fig = demoSupport.newFigure("Two acquisitions of pair P1", Visible=visible);
    layout = tiledlayout(fig, 2, 1, 'TileSpacing', 'compact', 'Padding', 'compact');
    tab10 = patworks.plotting.internal.colorMap('tab10');
    ax = spectrumAxes(layout);
    plot(ax, d.Shift, d.X(1, :), '-', 'Color', tab10(1, :), 'LineWidth', 1.2, 'DisplayName', 'acquisition 1');
    plot(ax, d.Shift, d.X(2, :), '-', 'Color', tab10(2, :), 'LineWidth', 1.2, 'DisplayName', 'acquisition 2');
    finishSpectrum(ax, "Pair P1 overlaid", "Dark-corrected counts, simulated", "Counts");
    ax2 = spectrumAxes(layout);
    plot(ax2, d.Shift, difference, '-', 'Color', [0.47 0.44 0.43], 'LineWidth', 1.0, ...
        'DisplayName', 'acquisition 1 - acquisition 2');
    yline(ax2, 0, '-', 'Color', [0.4 0.4 0.4], 'HandleVisibility', 'off');
    finishSpectrum(ax2, "Difference", "Spikes up: in acquisition 1; down: in acquisition 2", "Counts");
    linkaxes([ax ax2], 'x');
end

function markReplaced(ax, shift, values)
    %markReplaced - Coral circles at the original values of replaced channels
    coral = patworks.plotting.internal.colorRgb(patworks.plotting.Style.ThresholdColor);
    if ~isempty(values)
        plot(ax, shift, values, 'o', 'Color', coral, 'LineWidth', 1.5, ...
            'DisplayName', 'replaced channel (original value)');
    end
end

function markReview(ax, shift, review)
    %markReview - Coral band over each run of channels kept for review
    coral = patworks.plotting.internal.colorRgb(patworks.plotting.Style.ThresholdColor);
    edges = diff([false, review, false]);
    first = find(edges == 1);
    last = find(edges == -1) - 1;
    for e = 1:numel(first)
        visibility = 'off';
        if e == 1
            visibility = 'on';
        end
        xregion(ax, shift(first(e)) - 1, shift(last(e)) + 1, 'FaceColor', coral, 'FaceAlpha', 0.15, ...
            'DisplayName', 'kept for review', 'HandleVisibility', visibility);
    end
end

function fig = drawRepairs(d, row, corrected, replaced, review, heading, visible)
    %drawRepairs - One acquisition before and after, with its replaced and reviewed channels
    fig = demoSupport.newFigure(heading, Visible=visible);
    layout = tiledlayout(fig, 1, 1, 'Padding', 'compact');
    tab10 = patworks.plotting.internal.colorMap('tab10');
    ax = spectrumAxes(layout);
    plot(ax, d.Shift, d.X(row, :), '-', 'Color', [0.70 0.70 0.70], 'LineWidth', 1.0, 'DisplayName', 'measured');
    plot(ax, d.Shift, corrected, '-', 'Color', tab10(1, :), 'LineWidth', 1.2, 'DisplayName', 'corrected');
    markReplaced(ax, d.Shift(replaced), d.X(row, replaced));
    markReview(ax, d.Shift, review);
    finishSpectrum(ax, heading, sprintf("%d channels replaced, %d kept for review", nnz(replaced), nnz(review)), ...
        "Counts");
end

function fig = drawTriple(d, rows, corrected, info, visible)
    %drawTriple - The three corrected acquisitions of T1 with the decisions of each
    fig = demoSupport.newFigure("Triple T1: Method=""replicates""", Visible=visible);
    layout = tiledlayout(fig, 1, 1, 'Padding', 'compact');
    tab10 = patworks.plotting.internal.colorMap('tab10');
    ax = spectrumAxes(layout);
    index = find(rows);
    for k = 1:numel(index)
        plot(ax, d.Shift, corrected(k, :), '-', 'Color', tab10(k, :), 'LineWidth', 1.2, ...
            'DisplayName', sprintf('acquisition %d, corrected', k));
    end
    [k, channel] = find(info.Replaced);
    markReplaced(ax, d.Shift(channel), d.X(sub2ind(size(d.X), index(k), channel)));
    markReview(ax, d.Shift, any(info.Review, 1));
    finishSpectrum(ax, "Triple T1: Method=""replicates""", ...
        sprintf("%d channels replaced, %d kept for review", nnz(info.Replaced), nnz(info.Review)), "Counts");
end

function fig = drawNarrowBand(d, hampelSpectrum, hampelReplaced, pairSpectrum, visible)
    %drawNarrowBand - The narrow band of P1 acquisition 1: measured, HampelFilter, Method="pair"
    fig = demoSupport.newFigure("Narrow band: HampelFilter and Method=""pair""", Visible=visible);
    layout = tiledlayout(fig, 1, 1, 'Padding', 'compact');
    tab10 = patworks.plotting.internal.colorMap('tab10');
    coral = patworks.plotting.internal.colorRgb(patworks.plotting.Style.ThresholdColor);
    ax = spectrumAxes(layout);
    near = d.Shift >= 940 & d.Shift <= 1060;
    changed = near & hampelReplaced;
    plot(ax, d.Shift(near), d.X(1, near), '-', 'Color', tab10(1, :), 'LineWidth', 1.5, 'DisplayName', 'measured');
    plot(ax, d.Shift(near), pairSpectrum(near), 'o', 'Color', tab10(3, :), 'MarkerSize', 5, ...
        'DisplayName', 'removeCosmicRays, Method="pair"');
    plot(ax, d.Shift(near), hampelSpectrum(near), '--', 'Color', tab10(2, :), 'LineWidth', 1.5, ...
        'DisplayName', 'HampelFilter, window 7');
    plot(ax, d.Shift(changed), d.X(1, changed), 'x', 'Color', coral, 'LineWidth', 1.5, ...
        'MarkerSize', 9, 'DisplayName', 'changed by HampelFilter');
    finishSpectrum(ax, "The narrow band at 1000 cm^-1 (P1, acquisition 1)", ...
        sprintf("HampelFilter moves the apex from %d to %d counts; Method=""pair"" leaves it", ...
        d.X(1, d.NarrowBandChannel), hampelSpectrum(d.NarrowBandChannel)), "Counts");
end

function fig = drawUBS(d, rows, info, visible)
    %drawUBS - The brighter acquisition of G1, its UBS upper bound and the flagged channels
    fig = demoSupport.newFigure("Method=""ubs"" after a gain change", Visible=visible);
    layout = tiledlayout(fig, 1, 1, 'Padding', 'compact');
    tab10 = patworks.plotting.internal.colorMap('tab10');
    coral = patworks.plotting.internal.colorRgb(patworks.plotting.Style.ThresholdColor);
    index = find(rows);
    bright = find(d.Group(index) == "G1" & d.Power(index) > 1, 1);
    other = find(d.Group(index) == "G1" & d.Power(index) == 1, 1);
    ax = spectrumAxes(layout);
    plot(ax, d.Shift, d.X(index(bright), :), '-', 'Color', tab10(1, :), 'LineWidth', 1.2, ...
        'DisplayName', 'acquisition 1 (108 % power)');
    plot(ax, d.Shift, d.X(index(other), :), '-', 'Color', tab10(2, :), 'LineWidth', 1.2, ...
        'DisplayName', 'acquisition 2');
    plot(ax, d.Shift, info.Limit(bright, :), '--', 'Color', coral, 'LineWidth', 1.2, ...
        'DisplayName', 'UBS upper bound cB + 3.5*sqrt(min(A, cB) + SigNu)');
    flagged = info.Flagged(bright, :);
    plot(ax, d.Shift(flagged), d.X(index(bright), flagged), '.', 'Color', coral, 'MarkerSize', 8, ...
        'DisplayName', 'flagged and replaced by cB');
    finishSpectrum(ax, "Method=""ubs"" on a clean pair after a gain change", ...
        sprintf("c = %.3f (at most 1); %d of %d channels flagged; SigNu = 25 counts^2", ...
        info.Scale(bright), nnz(flagged), numel(d.Shift)), "Counts");
end
