function fig = plotChallenge(result, options)
    %plotChallenge - Plot the response curve and alarm rates of a challenge study
    %   F = patworks.validation.plotChallenge(R) draws a result of
    %   challengeModel in two panels. Left: the criterion value against
    %   severity (with repeats, the judged upper quantile and the mean), the
    %   limit, the contiguous passing range shaded on each side of nominal,
    %   failed severities marked by how the diagnostics saw them (detected,
    %   silent or partly silent, not assessed) and severities with
    %   abstentions marked at the limit. Right: the fraction of evaluated
    %   scans that failed and that raised a T², Q or any alarm, with the
    %   nominal false-alarm rate 1 - Confidence; without diagnostics only
    %   the failure rate. Every value drawn is in R.Summary (CriterionValue,
    %   CriterionMean, Status, Detection, NumAbstained, FailureRate,
    %   AlarmRate, T2AlarmRate, QAlarmRate), R.PassingRange and R.Design
    %   (Limit, Confidence).
    %
    %   Options:
    %       Visible - "on" (default) or "off"
    %
    %   Example:
    %       model = fit(patworks.regression.PLS(NumComponents=2), [1 2 3; 2 1 4; 3 3 2; 4 2 5], [1; 2; 3; 4]);
    %       r = patworks.validation.challengeModel(model, [2 2 3; 3 2 4], "gain", ...
    %           [-0.2 -0.1 0.1 0.2], Limit=0.3);
    %       patworks.validation.plotChallenge(r, Visible="off");
    %
    %   See also challengeModel, compareChallenges
    arguments
        result (1,1) struct
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    requireChallenge(result);
    options.Visible = patworks.internal.onOff(options.Visible);
    S = patworks.plotting.Style;
    palette = patworks.plotting.internal.colorMap('tab10');
    fig = figure('Visible', options.Visible, 'Name', 'Model challenge', 'NumberTitle', 'off', ...
        'Position', [120 120 1080 500], 'Color', 'white', 'DefaultAxesColorOrder', palette);
    patworks.plotting.internal.lightFigure(fig);
    try
        layout = tiledlayout(fig, 1, 2, 'Padding', 'compact', 'TileSpacing', 'compact');
        title(layout, "Challenge | " + result.Design.Disturbance, 'FontName', S.FontName, ...
            'FontSize', S.TitleFontSize, 'FontWeight', 'bold', 'Interpreter', 'none');
        drawResponse(nexttile(layout), result, palette, S);
        drawAlarms(nexttile(layout), result, palette, S);
    catch exception
        delete(fig);
        rethrow(exception);
    end
end

function requireChallenge(result)
    needed = ["Severity" "Status" "Detection" "CriterionValue" "CriterionMean" "NumAbstained" ...
        "NumRepeats" "FailureRate" "AlarmRate" "T2AlarmRate" "QAlarmRate"];
    valid = isfield(result, 'Design') && isstruct(result.Design) && ...
        isfield(result.Design, 'Study') && isequal(result.Design.Study, "challengeModel") && ...
        isfield(result, 'Summary') && istable(result.Summary) && ...
        all(ismember(needed, string(result.Summary.Properties.VariableNames))) && ...
        isfield(result, 'PassingRange') && isfield(result, 'DiagnosticsAvailable');
    if ~valid
        error('patworks:validation:InvalidChallengeResult', ...
            'Supply a result of patworks.validation.challengeModel.');
    end
end

function drawResponse(ax, result, palette, S)
    patworks.plotting.internal.styleAxes(ax, Mode="scatter", Compact=true);
    hold(ax, 'on');
    summary = result.Summary;
    design = result.Design;
    severity = summary.Severity;
    limit = design.Limit;
    repeats = summary.NumRepeats(1);
    coral = patworks.plotting.internal.colorRgb(S.ThresholdColor);
    handles = gobjects(0, 1);

    % The contiguous passing range, shaded separately on each side.
    range = result.PassingRange;
    sides = [range(1) 0; 0 range(2)];
    shaded = false;
    for side = 1:2
        if all(isfinite(sides(side, :))) && sides(side, 2) > sides(side, 1)
            region = xregion(ax, sides(side, 1), sides(side, 2), 'FaceColor', palette(3, :), ...
                'FaceAlpha', 0.15, 'EdgeColor', 'none', 'DisplayName', 'Contiguous passing range');
            if shaded
                region.HandleVisibility = 'off';
            else
                handles(end+1, 1) = region; %#ok<AGROW>
                shaded = true;
            end
        end
    end

    label = string(design.Criterion);
    if repeats > 1
        label = sprintf("%s, %g quantile of %d repeats (judged)", design.Criterion, ...
            design.RepeatQuantile, repeats);
    end
    curve = plot(ax, severity, summary.CriterionValue, '-o', 'Color', palette(1, :), ...
        'MarkerFaceColor', palette(1, :), 'MarkerEdgeColor', 'white', 'LineWidth', S.LineWidth, ...
        'MarkerSize', 7, 'DisplayName', label);
    patworks.plotting.internal.attachDataTips(curve, {"Coverage", summary.Coverage; ...
        "Failed scans", summary.NumFailedSamples}, XLabel="Severity", YLabel=string(design.Criterion));
    handles(end+1, 1) = curve;
    if repeats > 1
        handles(end+1, 1) = plot(ax, severity, summary.CriterionMean, '--', 'Color', palette(1, :), ...
            'LineWidth', 1.2, 'DisplayName', sprintf("%s, mean of %d repeats", design.Criterion, repeats));
    end
    handles(end+1, 1) = yline(ax, limit, '--', 'Color', coral, 'LineWidth', 1.6, ...
        'DisplayName', sprintf("Limit %g", limit));

    failed = summary.Status == "fail" & isfinite(summary.CriterionValue);
    detected = failed & summary.Detection == "detected";
    silent = failed & ismember(summary.Detection, ["silent" "partly silent"]);
    unassessed = failed & ~detected & ~silent;
    groups = {detected, '^', palette(2, :), "Failed, detected by T² or Q"; ...
        silent, 'v', palette(5, :), "Failed, silent or partly silent (no alarm)"; ...
        unassessed, 's', palette(6, :), "Failed, diagnostics not assessed"};
    for g = 1:size(groups, 1)
        rows = groups{g, 1};
        if any(rows)
            handles(end+1, 1) = plot(ax, severity(rows), summary.CriterionValue(rows), groups{g, 2}, ...
                'LineStyle', 'none', 'Color', groups{g, 3}, 'MarkerFaceColor', groups{g, 3}, ...
                'MarkerEdgeColor', 'white', 'MarkerSize', 10, 'DisplayName', groups{g, 4}); %#ok<AGROW>
        end
    end
    abstaining = summary.NumAbstained > 0;
    if any(abstaining)
        level = summary.CriterionValue(abstaining);
        level(~isfinite(level)) = limit;
        handles(end+1, 1) = plot(ax, severity(abstaining), level, 'd', 'LineStyle', 'none', ...
            'Color', palette(8, :), 'MarkerFaceColor', palette(8, :), 'MarkerEdgeColor', 'white', ...
            'MarkerSize', 9, 'DisplayName', "Abstention (no prediction; drawn at the limit)");
    end

    patworks.validation.internal.startAtZero(ax, limit);
    xlabel(ax, "Severity (" + design.SeverityUnits + ")", 'FontName', S.FontName, 'Interpreter', 'none');
    ylabel(ax, string(design.Criterion), 'FontName', S.FontName, 'Interpreter', 'none');
    title(ax, "Response Curve", 'FontName', S.FontName, 'FontWeight', 'bold');
    patworks.plotting.internal.enableInteractiveLegend(ax, handles, 'Location', 'best');
    ax.Tag = 'PATworksChallengeResponse';
end

function drawAlarms(ax, result, palette, S)
    patworks.plotting.internal.styleAxes(ax, Mode="scatter", Compact=true);
    hold(ax, 'on');
    summary = result.Summary;
    severity = summary.Severity;
    coral = patworks.plotting.internal.colorRgb(S.ThresholdColor);
    handles = gobjects(0, 1);
    handles(end+1, 1) = plot(ax, severity, summary.FailureRate, '-o', 'Color', palette(1, :), ...
        'MarkerFaceColor', palette(1, :), 'MarkerEdgeColor', 'white', 'LineWidth', S.LineWidth, ...
        'MarkerSize', 7, 'DisplayName', "Failed scans");
    if result.DiagnosticsAvailable
        handles(end+1, 1) = plot(ax, severity, summary.AlarmRate, '-s', 'Color', coral, ...
            'MarkerFaceColor', coral, 'MarkerEdgeColor', 'white', 'LineWidth', S.LineWidth, ...
            'MarkerSize', 7, 'DisplayName', "Any alarm (T² or Q)");
        handles(end+1, 1) = plot(ax, severity, summary.T2AlarmRate, '--^', 'Color', palette(2, :), ...
            'LineWidth', 1.2, 'DisplayName', "T² alarms");
        handles(end+1, 1) = plot(ax, severity, summary.QAlarmRate, '--v', 'Color', palette(5, :), ...
            'LineWidth', 1.2, 'DisplayName', "Q alarms");
        handles(end+1, 1) = yline(ax, 1 - result.Design.Confidence, ':', ...
            'Color', patworks.plotting.internal.colorRgb(S.ReferenceColor), 'LineWidth', 1.2, ...
            'DisplayName', sprintf("Nominal false-alarm rate per statistic (%g)", ...
            1 - result.Design.Confidence));
    else
        text(ax, 0.5, 0.92, 'No T² or Q: give CalibrationX', 'Units', 'normalized', ...
            'HorizontalAlignment', 'center', 'FontName', S.FontName);
    end
    ylim(ax, [0 1]);
    xlabel(ax, "Severity (" + result.Design.SeverityUnits + ")", 'FontName', S.FontName, ...
        'Interpreter', 'none');
    ylabel(ax, "Fraction of evaluated scans", 'FontName', S.FontName);
    title(ax, "Failures and Diagnostic Alarms", 'FontName', S.FontName, 'FontWeight', 'bold');
    patworks.plotting.internal.enableInteractiveLegend(ax, handles, 'Location', 'best');
    ax.Tag = 'PATworksChallengeAlarms';
end
