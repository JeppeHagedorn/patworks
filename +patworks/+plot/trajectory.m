function h = trajectory(model, data, options)
    %trajectory - Plot predictions over time or sample order, per batch
    %   H = patworks.plot.trajectory(MODEL,D) predicts every spectrum in the
    %   SpectralData D with MODEL and draws the prediction against time
    %   (Samples.Time, or TimeColumn) or, without a time column, against
    %   the row order. Reference values, where present, are drawn as hollow
    %   markers. It answers: how does the predicted property evolve during
    %   the process, does it track the reference, and does it drift?
    %
    %   H = patworks.plot.trajectory(MODEL,D,GroupBy="Batch") draws one line
    %   per batch.
    %
    %   H = patworks.plot.trajectory(MODEL,D,Chart="ewma") adds an EWMA of
    %   the predictions with its coral control limits; Chart="cusum" marks
    %   the samples where a two-sided tabular CUSUM signals. Both use
    %   patworks.monitoring.ResidualControlChart, fitted on the predictions
    %   of the ChartReference rows (default all rows: a Phase I chart) and
    %   run over all predictions in time order.
    %
    %   Options:
    %       TimeColumn     - Samples column with time (default "Time" when
    %                        present, else row order); datetime is shown in
    %                        hours from the first sample
    %       GroupBy        - Samples column with one line per value (e.g. "Batch")
    %       Chart          - "none" (default), "ewma" or "cusum"
    %       ChartReference - rows (logical or indices) that set the chart's
    %                        target and SD (default all rows)
    %       Target         - fixed chart target in response units (default
    %                        the mean of the reference predictions)
    %       Lambda, LimitMultiplier, Allowance, DecisionInterval - chart
    %                        settings passed to ResidualControlChart
    %       Response       - which response (default 1)
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per sample in drawing order (SampleID, RowNumber,
    %   Group, Time, Predicted, Reference, and with a chart EWMA,
    %   LowerLimit, UpperLimit, CUSUMPositive, CUSUMNegative, Alarm).
    %   H.Info holds the groups, the chart settings, Target, ReferenceScale
    %   and NumAlarms.
    %
    %   Example:
    %       d = patworks.datasets.load("glucose");
    %       model = fit(patworks.regression.PLS(NumComponents=6), d.where("Batch", [1 2 3]));
    %       patworks.plot.trajectory(model, d.where("Batch", [4 5]), GroupBy="Batch");
    %
    %   See also patworks.monitoring.ResidualControlChart, patworks.plot.residuals
    arguments
        model
        data
        options.TimeColumn (1,1) string = missing
        options.GroupBy (1,1) string = missing
        options.Chart (1,1) string {mustBeMember(options.Chart, ["none","ewma","cusum"])} = "none"
        options.ChartReference = []
        options.Target double = []
        options.Lambda (1,1) double = 0.2
        options.LimitMultiplier (1,1) double = 3
        options.Allowance (1,1) double = 0.5
        options.DecisionInterval (1,1) double = 5
        options.Response (1,1) double {mustBeInteger, mustBePositive} = 1
        options.Title (1,1) string = "Prediction trajectory"
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible (1,1) string = "on"
    end
    d = patworks.plot.internal.asData(data);
    r = options.Response;
    prediction = patworks.plot.internal.bPredict(model, d, r);
    reference = NaN(d.NumSamples, 1);
    if d.NumResponses >= r
        reference = d.Y(:, r);
    end
    [time, xText, timeColumn] = patworks.plot.internal.bTimeAxis(d, options.TimeColumn, false);
    if ismissing(options.GroupBy)
        group = repmat("All", d.NumSamples, 1);
        groups = "All";
    else
        if ~ismember(options.GroupBy, d.Samples.Properties.VariableNames)
            error('patworks:plot:GroupBy', 'Samples has no column "%s".', options.GroupBy);
        end
        spec = patworks.plot.internal.colorSpec(d, options.GroupBy);
        group = string(d.Samples.(options.GroupBy));
        groups = unique(group(~ismissing(group)), 'stable');
        if spec.Kind == "categorical"
            groups = spec.Groups(ismember(spec.Groups, groups));
        end
        groups = reshape(groups, [], 1);
    end

    % Global time order (stable for ties) drives both the lines and the chart.
    [~, order] = sort(time);
    if options.Chart ~= "none"
        chartTable = controlChart(prediction, order, options, d.NumSamples);
    end

    if d.NumResponses >= r
        yText = "Predicted " + d.responseLabel(r);
    else
        yText = "Prediction";
    end

    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "wide", options.Visible);
    S = patworks.plotting.Style;
    graphics = struct();
    graphics.Lines = gobjects(0, 1);
    graphics.References = gobjects(0, 1);
    legendHandles = gobjects(0, 1);
    legendLabels = strings(0, 1);
    rows = cell(numel(groups), 1);
    extra = 0;
    for k = 1:numel(groups)
        members = order(group(order) == groups(k));
        if isempty(members)
            continue
        end
        if numel(groups) == 1
            [color, marker] = patworks.plot.internal.roleStyle("calibration", 1);
        else
            [color, marker] = patworks.plot.internal.roleStyle(groups(k), extra + 1, groups);
            extra = extra + 1;
        end
        line = plot(ax, time(members), prediction(members), '-', 'Color', color, ...
            'LineWidth', S.LineWidth, 'Marker', '.', 'MarkerSize', 10, ...
            'DisplayName', groups(k));
        patworks.plotting.internal.attachDataTips(line, {"Sample", string(d.SampleID(members))}, ...
            XLabel=xText, YLabel="Predicted");
        graphics.Lines(end+1, 1) = line;
        if numel(groups) > 1
            legendHandles(end+1, 1) = line; %#ok<AGROW>
            legendLabels(end+1, 1) = groups(k); %#ok<AGROW>
        end
        assayed = members(isfinite(reference(members)));
        if ~isempty(assayed)
            refs = scatter(ax, time(assayed), reference(assayed), S.MarkerSize, color, marker, ...
                'LineWidth', 1.0, 'DisplayName', "Reference");
            patworks.plotting.internal.attachDataTips(refs, {"Sample", string(d.SampleID(assayed))}, ...
                XLabel=xText, YLabel="Reference");
            graphics.References(end+1, 1) = refs;
        end
        rows{k} = table(string(d.SampleID(members)), members, repmat(groups(k), numel(members), 1), ...
            time(members), prediction(members), reference(members), ...
            'VariableNames', {'SampleID', 'RowNumber', 'Group', 'Time', 'Predicted', 'Reference'});
    end
    data = vertcat(rows{~cellfun(@isempty, rows)});
    if ~isempty(graphics.References)
        legendHandles(end+1, 1) = graphics.References(1);
        legendLabels(end+1, 1) = "Reference";
    end

    info = struct('Response', r, 'TimeColumn', timeColumn, 'Groups', groups, ...
        'Chart', options.Chart, 'NumAlarms', 0);
    graphics.EWMA = [];
    graphics.Limits = gobjects(0, 1);
    graphics.Alarms = [];
    if options.Chart ~= "none"
        [~, where] = ismember(data.RowNumber, chartTable.RowNumber);
        data = [data, chartTable(where, 2:end)];
        sortedTime = time(order);
        coral = patworks.plotting.internal.colorRgb(S.ThresholdColor);
        if options.Chart == "ewma"
            graphics.EWMA = plot(ax, sortedTime, chartTable.EWMA, '-', 'Color', S.ReferenceColor, ...
                'LineWidth', 1.2, 'DisplayName', "EWMA");
            graphics.Limits = [ ...
                plot(ax, sortedTime, chartTable.UpperLimit, '--', 'Color', coral, 'LineWidth', 1.2, ...
                    'DisplayName', "EWMA limits"); ...
                plot(ax, sortedTime, chartTable.LowerLimit, '--', 'Color', coral, 'LineWidth', 1.2, ...
                    'HandleVisibility', 'off')];
            legendHandles(end+1:end+2, 1) = [graphics.EWMA; graphics.Limits(1)];
            legendLabels(end+1:end+2, 1) = ["EWMA"; "EWMA limits"];
        end
        alarm = chartTable.Alarm;
        if any(alarm)
            alarmRows = chartTable.RowNumber(alarm);
            graphics.Alarms = scatter(ax, time(alarmRows), prediction(alarmRows), ...
                S.MarkerSize * 2.2, coral, 'o', 'LineWidth', 1.4, ...
                'DisplayName', upper(options.Chart) + " alarm");
            patworks.plotting.internal.attachDataTips(graphics.Alarms, ...
                {"Sample", string(d.SampleID(alarmRows))}, XLabel=xText, YLabel="Predicted");
            legendHandles(end+1, 1) = graphics.Alarms;
            legendLabels(end+1, 1) = upper(options.Chart) + " alarm";
        end
        info.Target = chartTable.Properties.UserData.Target;
        info.ReferenceScale = chartTable.Properties.UserData.ReferenceScale;
        info.ReferenceCount = chartTable.Properties.UserData.ReferenceCount;
        info.Lambda = options.Lambda;
        info.LimitMultiplier = options.LimitMultiplier;
        info.Allowance = options.Allowance;
        info.DecisionInterval = options.DecisionInterval;
        info.NumAlarms = nnz(alarm);
        if options.Chart == "cusum"
            graphics.Metrics = patworks.plot.internal.card(ax, ...
                "CUSUM k = " + patworks.plot.internal.formatValue(options.Allowance) + ...
                ", h = " + patworks.plot.internal.formatValue(options.DecisionInterval) + ...
                "  ·  " + info.NumAlarms + " alarms");
        end
    end
    ax.XLimitMethod = 'tight';

    graphics.Legend = [];
    if numel(legendLabels) > 1
        graphics.Legend = patworks.plotting.internal.enableInteractiveLegend(ax, ...
            legendHandles, cellstr(legendLabels), 'Location', 'best');
    end
    subtitleText = patworks.plot.internal.bSubtitle(options.Subtitle, model, d);
    patworks.plot.internal.finish(ax, options.Title, subtitleText, xText, yText);
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end

function result = controlChart(prediction, order, options, n)
    % Fit ResidualControlChart on the reference rows, then run it in time order.
    reference = options.ChartReference;
    if isempty(reference)
        reference = true(n, 1);
    elseif ~islogical(reference)
        mask = false(n, 1);
        mask(reference) = true;
        reference = mask;
    end
    reference = reshape(reference, [], 1);
    if numel(reference) ~= n
        error('patworks:plot:ChartReference', 'ChartReference needs one logical value per sample (%d).', n);
    end
    chart = patworks.monitoring.ResidualControlChart(Lambda=options.Lambda, ...
        LimitMultiplier=options.LimitMultiplier, Allowance=options.Allowance, ...
        DecisionInterval=options.DecisionInterval);
    inOrder = order(reference(order));
    chart = chart.fit(prediction(inOrder), Target=options.Target);
    values = chart.update(prediction(order));
    if options.Chart == "ewma"
        alarm = values.EWMAAlarm;
    else
        alarm = values.CUSUMAlarm;
    end
    result = table(order, values.EWMA, values.LowerLimit, values.UpperLimit, ...
        values.CUSUMPositive, values.CUSUMNegative, alarm, ...
        'VariableNames', {'RowNumber', 'EWMA', 'LowerLimit', 'UpperLimit', ...
        'CUSUMPositive', 'CUSUMNegative', 'Alarm'});
    result.Properties.UserData = struct('Target', chart.Target, ...
        'ReferenceScale', chart.ReferenceScale, 'ReferenceCount', chart.CalibrationCount);
end
