function result = demoKalmanFilter(options)
    %demoKalmanFilter - Track an in-line API trace with a Kalman filter through a step and a gap
    %   RESULT = demoKalmanFilter simulates two runs of an in-line NIR
    %   method that predicts the API content (% w/w) every 30 s, 240 scans
    %   (2 h) each. The true content wanders slowly, changes abruptly once
    %   (a feeder set-point change) and the measurement stops for a while
    %   (probe cleaning). Each prediction carries an error of SD 0.25 % w/w,
    %   the repeatability the NIR method was validated with.
    %
    %   A random-walk Kalman filter (F = H = 1) is compared with the raw
    %   predictions, persistence (the last prediction carried forward) and a
    %   moving average of the last W predictions. The process noise Q and
    %   the window W are chosen on a DEVELOPMENT run (lowest RMSE against
    %   its known truth) and judged on a separate EVALUATION run with a
    %   different step and gap; R is the validated method variance. The
    %   demo reports tracking error (RMSE against the simulated truth), lag
    %   at the change (scans until the estimate first comes within
    %   0.3 % w/w of the new true level), the posterior SD during the gap
    %   and what a misspecified Q or R does. There is no smoothing and no
    %   estimation of Q or R by the filter.
    %
    %   RESULT = demoKalmanFilter(Visible="off") hides figures and
    %   CreateFigures=false returns the numbers without graphics. RESULT
    %   holds Figures, Metrics, Development and Evaluation (the simulated
    %   runs), Comparison and Misspecification (tables) and Filter (the
    %   kalmanFilter result on the evaluation run).
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.monitoring.kalmanFilter,
    %       patworks.monitoring.movingBlockSD, demoBlendMonitoring
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.CreateFigures (1,1) logical = true
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    mode = options.PauseBetweenSteps;
    figures = gobjects(1,0);

    demoSupport.reviewStep(mode,1,"Simulate a development run and an evaluation run", ...
        "Two runs of 240 scans, one NIR prediction every 30 s. The development run steps up by 0.8 % w/w at scan 91 and has no measurement at scans 150-165; the evaluation run steps down by 1.0 % w/w at scan 121 and has no measurement at scans 161-180. The truth is known because it is simulated. How much of the scan-to-scan scatter is the process, and how much is the method?");
    % @demo 1
    development = simulateRun(11, 91, 0.8, [150 165]);
    evaluation = simulateRun(22, 121, -1.0, [161 180]);
    R = 0.25^2;           % variance of one prediction, (% w/w)^2, from the method validation
    x0 = 10;              % target content before the first scan, % w/w
    P0 = 1;               % its variance: a vague start
    % @end
    demoSupport.observe(mode,table(["development"; "evaluation"], [development.StepAt; evaluation.StepAt], ...
        [development.StepSize; evaluation.StepSize], [development.Gap; evaluation.Gap], ...
        'VariableNames', ["Run", "StepScan", "StepSize", "GapScans"]));
    if options.CreateFigures
        runFigure = drawRun(evaluation, options.Visible);
        figures(end+1) = runFigure;
        demoSupport.observe(mode,runFigure);
    end

    demoSupport.reviewStep(mode,2,"Choose Q and the moving-average window on the development run only", ...
        "R is fixed at the validated method variance. Q (how much the true content may move per scan) and the window W of the moving average are the choices: each is set to the value with the lowest RMSE against the development truth. The evaluation run is not looked at.");
    % @demo 2
    candidateQ = 10.^(-5:0.5:-1);
    developmentError = zeros(size(candidateQ));
    for k = 1:numel(candidateQ)
        trial = patworks.monitoring.kalmanFilter(development.Measured, 1, 1, candidateQ(k), R, x0, P0);
        developmentError(k) = rmse(trial.State, development.Truth);
    end
    [~, best] = min(developmentError);
    Q = candidateQ(best);
    windows = 2:12;
    windowError = arrayfun(@(w) rmse(movingAverage(development.Measured, w), development.Truth), windows);
    [~, bestWindow] = min(windowError);
    W = windows(bestWindow);
    % @end
    demoSupport.observe(mode,table(candidateQ.', developmentError.', ...
        'VariableNames', ["Q", "DevelopmentRMSE"]));
    if demoSupport.showSteps(mode)
        fprintf('Chosen on the development run: Q = %.2g (%% w/w)^2 per scan, moving-average window W = %d scans.\n', Q, W);
    end

    demoSupport.reviewStep(mode,3,"Judge the choices on the evaluation run", ...
        "Same Q, R and W, new run. RMSE is against the simulated truth over every scan with an estimate (the raw predictions have none in the gap); lag is the number of scans after the step until the estimate first comes within 0.3 % w/w of the new true level. Does the filter beat the moving average, and what does it cost at the step?");
    % @demo 3
    filtered = patworks.monitoring.kalmanFilter(evaluation.Measured, 1, 1, Q, R, x0, P0);
    tolerance = 0.3;      % % w/w
    estimates = [evaluation.Measured, fillmissing(evaluation.Measured, 'previous'), ...
        movingAverage(evaluation.Measured, W), filtered.State];
    names = ["raw predictions"; "persistence"; "moving average, W = " + W; "Kalman filter"];
    comparison = summarise(names, estimates, evaluation, tolerance);
    % @end
    demoSupport.observe(mode,comparison);
    sd = sqrt(squeeze(filtered.Covariance));
    if options.CreateFigures
        trackingFigure = drawTracking(evaluation, estimates, names, sd, options.Visible);
        figures(end+1) = trackingFigure;
        demoSupport.observe(mode,trackingFigure);
    end

    demoSupport.reviewStep(mode,4,"Read the uncertainty through the gap", ...
        "In the gap the filter only predicts: the estimate stays at its last value and its variance grows by Q every scan. Persistence and the moving average also hold their last value, but say nothing about how far the truth may have moved. Is the true content inside the +/- 2 SD band, and are the innovations as large as the filter expects (normalised innovation variance near 1)?");
    % @demo 4
    gap = evaluation.Gap(1):evaluation.Gap(2);
    inside = abs(filtered.State - evaluation.Truth) <= 2*sd;
    innovationRatio = mean(filtered.Innovation.^2 ./ squeeze(filtered.InnovationCovariance), 'omitnan');
    gapSummary = table(sd(gap(1) - 1), sd(gap(end)), mean(inside(gap)), mean(inside), innovationRatio, ...
        'VariableNames', ["SDBeforeGap", "SDAtGapEnd", "CoverageInGap", "CoverageOverall", "InnovationRatio"]);
    % @end
    demoSupport.observe(mode,gapSummary);

    demoSupport.reviewStep(mode,5,"Misspecify Q or R", ...
        "Q 100 times too small trusts the model too much: the estimate is smooth but follows the step only after many scans, and its SD is too narrow to cover the truth. Q 100 times too large passes most of the method noise through. R 10 times too small (claiming the method is better than it is) also passes noise and makes the reported SD too narrow. The innovation ratio shows each misfit without the truth.");
    % @demo 5
    variants = ["Q / 100"; "chosen Q and R"; "Q x 100"; "R / 10"];
    choices = [Q/100, R; Q, R; 100*Q, R; Q, R/10];
    misspecification = table(variants, choices(:, 1), choices(:, 2), zeros(4, 1), zeros(4, 1), ...
        zeros(4, 1), zeros(4, 1), 'VariableNames', ["Setting", "Q", "R", "RMSE", "LagScans", ...
        "CoverageOverall", "InnovationRatio"]);
    variantStates = zeros(numel(evaluation.Truth), 4);
    for k = 1:4
        v = patworks.monitoring.kalmanFilter(evaluation.Measured, 1, 1, choices(k, 1), choices(k, 2), x0, P0);
        vsd = sqrt(squeeze(v.Covariance));
        variantStates(:, k) = v.State;
        misspecification.RMSE(k) = rmse(v.State, evaluation.Truth);
        misspecification.LagScans(k) = lagAfterStep(v.State, evaluation, tolerance);
        misspecification.CoverageOverall(k) = mean(abs(v.State - evaluation.Truth) <= 2*vsd);
        misspecification.InnovationRatio(k) = mean(v.Innovation.^2 ./ squeeze(v.InnovationCovariance), 'omitnan');
    end
    % @end
    demoSupport.observe(mode,misspecification);
    if options.CreateFigures
        misspecFigure = drawVariants(evaluation, variantStates(:, [1 2 3]), variants([1 2 3]), options.Visible);
        figures(end+1) = misspecFigure;
        demoSupport.observe(mode,misspecFigure);
    end

    metrics = struct('ChosenQ', Q, 'R', R, 'MovingAverageWindow', W, ...
        'RawRMSE', comparison.RMSE(1), 'PersistenceRMSE', comparison.RMSE(2), ...
        'MovingAverageRMSE', comparison.RMSE(3), 'KalmanRMSE', comparison.RMSE(4), ...
        'MovingAverageLag', comparison.LagScans(3), 'KalmanLag', comparison.LagScans(4), ...
        'SDBeforeGap', gapSummary.SDBeforeGap, 'SDAtGapEnd', gapSummary.SDAtGapEnd, ...
        'CoverageOverall', gapSummary.CoverageOverall, 'InnovationRatio', gapSummary.InnovationRatio, ...
        'SmallQLag', misspecification.LagScans(1), 'LargeQRMSE', misspecification.RMSE(3), ...
        'SmallRCoverage', misspecification.CoverageOverall(4));
    result = demoSupport.result(mfilename, figures, metrics, ...
        ['Simulated in-line API trace (SD 0.25 % w/w per prediction, one every 30 s). Q and the moving-average ' ...
        'window were chosen on a development run and judged on a separate evaluation run. The filter tracks ' ...
        'about as well as a tuned moving average, follows the step within a few scans and, unlike the ' ...
        'alternatives, states how uncertain it is in the gap. A misspecified Q or R shows in the lag, the ' ...
        'noise and the innovation ratio. Q, R and the 0.3 % w/w tolerance are illustrative choices.']);
    result.Development = development;
    result.Evaluation = evaluation;
    result.Comparison = comparison;
    result.Misspecification = misspecification;
    result.Filter = filtered;
    if demoSupport.showSteps(mode)
        disp(result.Metrics);
    end
end

function run = simulateRun(seed, stepAt, stepSize, gap)
    %simulateRun - One seeded run: true API content (% w/w) and the NIR predictions
    %   The truth is 10 % w/w plus a random walk (SD 0.02 % w/w per scan)
    %   plus a step of STEPSIZE from scan STEPAT. Each prediction adds an
    %   independent error of SD 0.25 % w/w; scans GAP(1):GAP(2) are missing.
    stream = RandStream("mt19937ar", "Seed", seed);
    numScans = 240;
    draws = normalDraws(stream, numScans, 2);
    scan = (1:numScans).';
    truth = 10 + cumsum(0.02*draws(:, 1)) + stepSize*(scan >= stepAt);
    measured = truth + 0.25*draws(:, 2);
    measured(gap(1):gap(2)) = NaN;
    run = struct('Scan', scan, 'Truth', truth, 'Measured', measured, ...
        'StepAt', stepAt, 'StepSize', stepSize, 'Gap', gap);
end

function z = normalDraws(stream, numRows, numColumns)
    %normalDraws - Standard normal draws by inverting uniform draws of STREAM
    %   Base MATLAB; the inversion makes the draws reproducible outside
    %   MATLAB from the same Mersenne twister seed.
    z = sqrt(2)*erfinv(2*rand(stream, numRows, numColumns) - 1);
end

function estimate = movingAverage(z, window)
    %movingAverage - Causal mean of the last WINDOW observed values (held through gaps)
    observed = find(~isnan(z));
    estimate = NaN(size(z));
    for k = 1:numel(z)
        recent = observed(observed <= k);
        recent = recent(max(1, numel(recent) - window + 1):end);
        if ~isempty(recent)
            estimate(k) = mean(z(recent));
        end
    end
end

function value = rmse(estimate, truth)
    %rmse - Root mean squared error over the scans that have an estimate
    value = sqrt(mean((estimate - truth).^2, 'omitnan'));
end

function lag = lagAfterStep(estimate, run, tolerance)
    %lagAfterStep - Scans after the step until the estimate is first within TOLERANCE of the truth
    after = run.StepAt:numel(run.Truth);
    lag = find(abs(estimate(after) - run.Truth(after)) <= tolerance, 1) - 1;
    if isempty(lag)
        lag = NaN;
    end
end

function summary = summarise(names, estimates, run, tolerance)
    %summarise - RMSE over all scans, in the gap, and lag at the step for each estimate
    numEstimates = size(estimates, 2);
    gap = run.Gap(1):run.Gap(2);
    overall = zeros(numEstimates, 1);
    inGap = zeros(numEstimates, 1);
    lag = zeros(numEstimates, 1);
    for k = 1:numEstimates
        overall(k) = rmse(estimates(:, k), run.Truth);
        inGap(k) = rmse(estimates(gap, k), run.Truth(gap));
        lag(k) = lagAfterStep(estimates(:, k), run, tolerance);
    end
    summary = table(names, overall, lag, inGap, 'VariableNames', ["Estimate", "RMSE", "LagScans", "GapRMSE"]);
end

function fig = drawRun(run, visible)
    %drawRun - The evaluation run: raw predictions, the truth and the gap
    fig = demoSupport.newFigure("Simulated in-line API trace", Visible=visible);
    ax = axes(fig);
    hold(ax, 'on');
    shadeGap(ax, run);
    plot(ax, run.Scan, run.Measured, '.', 'Color', [0.47 0.44 0.43], 'MarkerSize', 10, ...
        'DisplayName', 'NIR prediction (SD 0.25 % w/w)');
    plot(ax, run.Scan, run.Truth, '-', 'Color', [0.30 0.30 0.30], 'LineWidth', 1.5, ...
        'DisplayName', 'true content (simulated)');
    patworks.plotting.internal.styleAxes(ax, Mode="spectral");
    patworks.plotting.internal.enableInteractiveLegend(legend(ax, 'Location', 'southwest'));
    patworks.plot.internal.finish(ax, "Evaluation run: in-line API predictions", ...
        sprintf("One prediction every 30 s  ·  step of %+.1f %% w/w at scan %d  ·  no measurement at scans %d-%d", ...
        run.StepSize, run.StepAt, run.Gap(1), run.Gap(2)), "Scan", "API (% w/w)");
end

function fig = drawTracking(run, estimates, names, sd, visible)
    %drawTracking - The four estimates against the truth, and the filter's posterior SD
    fig = demoSupport.newFigure("Tracking the evaluation run", Visible=visible);
    layout = tiledlayout(fig, 2, 1, 'TileSpacing', 'compact', 'Padding', 'compact');
    tab10 = patworks.plotting.internal.colorMap('tab10');
    ax = nexttile(layout);
    hold(ax, 'on');
    shadeGap(ax, run);
    plot(ax, run.Scan, estimates(:, 1), '.', 'Color', [0.47 0.44 0.43], 'MarkerSize', 8, 'DisplayName', names(1));
    plot(ax, run.Scan, run.Truth, '-', 'Color', [0.30 0.30 0.30], 'LineWidth', 1.5, ...
        'DisplayName', 'true content (simulated)');
    plot(ax, run.Scan, estimates(:, 2), '-', 'Color', tab10(3, :), 'LineWidth', 1.2, 'DisplayName', names(2));
    plot(ax, run.Scan, estimates(:, 3), '-', 'Color', tab10(2, :), 'LineWidth', 1.5, 'DisplayName', names(3));
    plot(ax, run.Scan, estimates(:, 4), '-', 'Color', tab10(1, :), 'LineWidth', 2, 'DisplayName', names(4));
    plot(ax, run.Scan, estimates(:, 4) + 2*sd, ':', 'Color', tab10(1, :), 'LineWidth', 1.2, ...
        'DisplayName', 'Kalman filter +/- 2 SD');
    plot(ax, run.Scan, estimates(:, 4) - 2*sd, ':', 'Color', tab10(1, :), 'LineWidth', 1.2, ...
        'HandleVisibility', 'off');
    patworks.plotting.internal.styleAxes(ax, Mode="spectral", Compact=true);
    patworks.plotting.internal.enableInteractiveLegend(legend(ax, 'Location', 'southwest', 'NumColumns', 2));
    patworks.plot.internal.finish(ax, "Estimates of the API content", ...
        "Q and W chosen on the development run", "", "API (% w/w)");
    ax2 = nexttile(layout);
    hold(ax2, 'on');
    shadeGap(ax2, run);
    plot(ax2, run.Scan, sd, '-', 'Color', tab10(1, :), 'LineWidth', 1.5, 'DisplayName', 'posterior SD of the filter');
    patworks.plotting.internal.styleAxes(ax2, Mode="spectral", Compact=true);
    patworks.plotting.internal.enableInteractiveLegend(legend(ax2, 'Location', 'northwest'));
    patworks.plot.internal.finish(ax2, "Uncertainty of the filtered estimate", ...
        "Grows by Q every scan without a measurement", "Scan", "SD (% w/w)");
    linkaxes([ax ax2], 'x');
end

function fig = drawVariants(run, states, labels, visible)
    %drawVariants - Filtered estimates with Q too small, as chosen and too large, near the step
    fig = demoSupport.newFigure("Misspecified process noise", Visible=visible);
    ax = axes(fig);
    hold(ax, 'on');
    tab10 = patworks.plotting.internal.colorMap('tab10');
    colors = tab10([5 1 2], :);
    shadeGap(ax, run);
    plot(ax, run.Scan, run.Measured, '.', 'Color', [0.47 0.44 0.43], 'MarkerSize', 8, ...
        'DisplayName', 'raw predictions');
    plot(ax, run.Scan, run.Truth, '-', 'Color', [0.30 0.30 0.30], 'LineWidth', 1.5, ...
        'DisplayName', 'true content (simulated)');
    for k = 1:numel(labels)
        plot(ax, run.Scan, states(:, k), '-', 'Color', colors(k, :), 'LineWidth', 1.8, ...
            'DisplayName', "Kalman filter, " + labels(k));
    end
    xlim(ax, [run.StepAt - 30, run.Gap(2) + 20]);
    patworks.plotting.internal.styleAxes(ax, Mode="spectral");
    patworks.plotting.internal.enableInteractiveLegend(legend(ax, 'Location', 'southwest'));
    patworks.plot.internal.finish(ax, "Too little and too much process noise", ...
        "Same evaluation run and R; only Q changes", "Scan", "API (% w/w)");
end

function shadeGap(ax, run)
    %shadeGap - Grey band over the scans without a measurement
    xregion(ax, run.Gap(1) - 0.5, run.Gap(2) + 0.5, 'FaceColor', [0.6 0.6 0.6], 'FaceAlpha', 0.15, ...
        'DisplayName', 'no measurement');
end
