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
    %   of the reference rows and run over the predictions in time order.
    %   Chart="shewhart" draws an individuals chart: a grey dotted centre
    %   line at the target and coral limits at target +/- LimitMultiplier *
    %   SD of the reference predictions (the sample SD, as in
    %   ResidualControlChart), with every value outside the limits marked
    %   as an alarm.
    %
    %   With GroupBy, every group (batch) gets its own chart, run over that
    %   group only in its own time order, so batches are never interleaved.
    %   Its reference rows are the ChartReference rows within the group or,
    %   without ChartReference, the first half of the group's samples in
    %   time order (at least two): limits come from the start of each run,
    %   not from the drift they should detect. A group without two distinct
    %   reference values gets no chart (H.Info.SkippedGroups). Without
    %   GroupBy the reference is ChartReference, or all rows (Phase I).
    %
    %   H = patworks.plot.trajectory(VALUES,D) or trajectory(VALUES) takes
    %   precomputed values (n-by-1, or one column per response) in place
    %   of a model: out-of-fold predictions, or prediction residuals for a
    %   residual control chart, which then needs no model. D may then be
    %   the SpectralData that gives time, groups and references, or be
    %   omitted (or the number of values) to plot against the row order.
    %
    %   Options:
    %       TimeColumn     - Samples column with time (default "Time" when
    %                        present, else row order); datetime is shown in
    %                        hours from the first sample
    %       GroupBy        - Samples column with one line per value (e.g. "Batch")
    %       Chart          - "none" (default), "ewma", "cusum" or "shewhart"
    %       ChartReference - rows (logical or indices) that set the chart's
    %                        target and SD (default all rows; with GroupBy
    %                        the first half of each group)
    %       Target         - fixed chart target in response units (default
    %                        the mean of the reference predictions)
    %       Lambda, LimitMultiplier, Allowance, DecisionInterval - chart
    %                        settings passed to ResidualControlChart
    %       Response       - which response, by column or name (default 1)
    %       YLabel         - y label (default "<response> (units)" with
    %                        reference values, else "Predicted <response>
    %                        (units)")
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per sample in drawing order (SampleID, RowNumber,
    %   Group, Time, Predicted, Reference, and with a chart EWMA,
    %   LowerLimit, UpperLimit, CUSUMPositive, CUSUMNegative, Alarm). For
    %   Chart="cusum" LowerLimit and UpperLimit are NaN: the CUSUM decision
    %   interval is DecisionInterval, in reference SDs. H.Info holds the
    %   groups, the chart settings, Target, ReferenceScale and
    %   ReferenceCount (scalars, or one per group with GroupBy),
    %   SkippedGroups and NumAlarms. Samples with a missing GroupBy value
    %   form the grey group "(missing)".
    %
    %   Example:
    %       d = patworks.datasets.load("glucose");
    %       model = fit(patworks.regression.PLS(NumComponents=6), d.where("Set", [1 2 3]));
    %       patworks.plot.trajectory(model, d.where("Set", 5), GroupBy="Batch");
    %
    %       residuals = [0.2*randn(40, 1); 0.2*randn(20, 1) + 0.4];
    %       patworks.plot.trajectory(residuals, Chart="shewhart", ChartReference=1:40, ...
    %           Target=0, YLabel="Prediction minus reference");
    %
    %   See also patworks.monitoring.ResidualControlChart, patworks.plot.residuals
    arguments
        model
        data = []
        options.TimeColumn (1,1) string = missing
        options.GroupBy (1,1) string = missing
        options.Chart (1,1) string {mustBeMember(options.Chart, ["none","ewma","cusum","shewhart"])} = "none"
        options.ChartReference = []
        options.Target double = []
        options.Lambda (1,1) double = 0.2
        options.LimitMultiplier (1,1) double = 3
        options.Allowance (1,1) double = 0.5
        options.DecisionInterval (1,1) double = 5
        options.Response {patworks.plot.internal.mustBeResponse} = 1
        options.YLabel (1,1) string = missing
        options.Title (1,1) string = "Prediction trajectory"
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    if isnumeric(model) && (isempty(data) || (isnumeric(data) && isscalar(data)))
        % Precomputed values without data: plot them against the row order.
        d = patworks.SpectralData(zeros(size(model, 1), 1), AxisName="Value");
    elseif isempty(data)
        error('patworks:plot:Data', 'Supply the SpectralData to predict.');
    else
        d = patworks.plot.internal.asData(data);
    end
    r = patworks.plot.internal.responseIndex(options.Response, d);
    prediction = patworks.plot.internal.bPredict(model, d, r);
    reference = NaN(d.NumSamples, 1);
    if d.NumResponses >= r
        reference = d.Y(:, r);
    end
    [time, xText, timeColumn] = patworks.plot.internal.bTimeAxis(d, options.TimeColumn, false);
    grouped = ~ismissing(options.GroupBy);
    if ~grouped
        group = repmat("All", d.NumSamples, 1);
        groups = "All";
        names = groups;
    else
        if ~ismember(options.GroupBy, d.Samples.Properties.VariableNames)
            error('patworks:plot:GroupBy', 'Samples has no column "%s".', options.GroupBy);
        end
        spec = patworks.plot.internal.colorSpec(d, options.GroupBy);
        [~, missingLabel] = patworks.plot.internal.missingColor();
        if spec.Kind == "categorical"
            group = spec.Values;
            groups = spec.Groups;
        else
            group = string(d.Samples.(options.GroupBy));
            group(spec.Missing) = missingLabel;
            groups = unique(group(~spec.Missing), 'stable');
            if any(spec.Missing)
                groups(end+1) = missingLabel;
            end
        end
        groups = reshape(groups, [], 1);
        names = patworks.plot.internal.groupNames(groups, options.GroupBy);
    end

    % Time order (stable for ties) drives the lines and, per group, the charts.
    [~, order] = sort(time);
    if options.Chart ~= "none"
        chartTable = controlChart(prediction, order, group, groups, grouped, options, d.NumSamples);
    end

    if ~ismissing(options.YLabel)
        yText = options.YLabel;
    elseif any(isfinite(reference))
        yText = d.responseLabel(r);   % predictions and references share the axis
    elseif d.NumResponses >= r
        yText = "Predicted " + d.responseLabel(r);
    elseif isnumeric(model)
        yText = "Value";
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
        % The palette position counts empty groups too, so a group keeps its colour.
        index = extra + 1;
        if ~patworks.plot.internal.isStandardRole(groups(k))
            extra = extra + 1;
        end
        if isempty(members)
            continue
        end
        if numel(groups) == 1
            [color, marker] = patworks.plot.internal.roleStyle("calibration", 1);
        else
            [color, marker] = patworks.plot.internal.roleStyle(groups(k), index, groups);
        end
        line = plot(ax, time(members), prediction(members), '-', 'Color', color, ...
            'LineWidth', S.LineWidth, 'Marker', '.', 'MarkerSize', 10, ...
            'DisplayName', names(k));
        patworks.plotting.internal.attachDataTips(line, {"Sample", string(d.SampleID(members))}, ...
            XLabel=xText, YLabel="Predicted");
        graphics.Lines(end+1, 1) = line;
        if numel(groups) > 1 || any(isfinite(reference))
            legendHandles(end+1, 1) = line; %#ok<AGROW>
            legendLabels(end+1, 1) = names(k); %#ok<AGROW>
            if ~grouped
                legendLabels(end) = "Predicted";
            end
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
        key = graphics.References(1);
        if numel(graphics.References) > 1
            % A grey key: the hollow markers of every group are references.
            key = plot(ax, NaN, NaN, 'o', 'Color', S.ReferenceColor, 'MarkerSize', 7, ...
                'LineWidth', 1.0, 'DisplayName', "Reference");
        end
        legendHandles(end+1, 1) = key;
        legendLabels(end+1, 1) = "Reference";
    end

    info = struct('Response', r, 'TimeColumn', timeColumn, 'Groups', groups, ...
        'Chart', options.Chart, 'NumAlarms', 0);
    graphics.EWMA = [];
    graphics.Centre = [];
    graphics.Limits = gobjects(0, 1);
    graphics.Alarms = [];
    limitLines = gobjects(0, 1);   % only yline limits: MATLAB counts plotted ones itself
    cardText = "";
    if options.Chart ~= "none"
        [~, where] = ismember(data.RowNumber, chartTable.RowNumber);
        data = [data, chartTable(where, 2:end)];
        coral = patworks.plotting.internal.colorRgb(S.ThresholdColor);
        chartInfo = chartTable.Properties.UserData;
        segments = chartInfo.Segments;
        if options.Chart == "ewma"
            graphics.EWMA = gobjects(0, 1);
            for k = 1:numel(segments)
                rowsK = segments{k};
                if isempty(rowsK) || all(isnan(chartTable.EWMA(ismember(chartTable.RowNumber, rowsK))))
                    continue
                end
                [~, at] = ismember(rowsK, chartTable.RowNumber);
                graphics.EWMA(end+1, 1) = plot(ax, time(rowsK), chartTable.EWMA(at), '-', ...
                    'Color', S.ReferenceColor, 'LineWidth', 1.2, 'DisplayName', "EWMA");
                graphics.Limits(end+1:end+2, 1) = [ ...
                    plot(ax, time(rowsK), chartTable.UpperLimit(at), '--', 'Color', coral, ...
                        'LineWidth', 1.2, 'DisplayName', "EWMA limits"); ...
                    plot(ax, time(rowsK), chartTable.LowerLimit(at), '--', 'Color', coral, ...
                        'LineWidth', 1.2, 'HandleVisibility', 'off')];
            end
            if ~isempty(graphics.EWMA)
                set(graphics.EWMA(2:end), 'HandleVisibility', 'off');
                set(graphics.Limits(3:end), 'HandleVisibility', 'off');
                legendHandles(end+1:end+2, 1) = [graphics.EWMA(1); graphics.Limits(1)];
                legendLabels(end+1:end+2, 1) = ["EWMA"; "EWMA limits"];
            end
        elseif options.Chart == "shewhart"
            limitText = sprintf("±%g SD limits", options.LimitMultiplier);
            if ~grouped
                graphics.Centre = yline(ax, chartInfo.Target, ':', 'Color', S.ZeroLineColor, ...
                    'LineWidth', 1.2, 'HandleVisibility', 'off');
                graphics.Limits = [ ...
                    yline(ax, chartTable.UpperLimit(1), '--', 'Color', coral, 'LineWidth', 1.2, ...
                        'DisplayName', limitText); ...
                    yline(ax, chartTable.LowerLimit(1), '--', 'Color', coral, 'LineWidth', 1.2, ...
                        'HandleVisibility', 'off')];
                limitLines = [graphics.Centre; graphics.Limits];
            else
                graphics.Centre = gobjects(0, 1);
                for k = 1:numel(segments)
                    rowsK = segments{k};
                    if isempty(rowsK) || ~isfinite(chartInfo.Target(k))
                        continue
                    end
                    [~, at] = ismember(rowsK, chartTable.RowNumber);
                    span = [min(time(rowsK)), max(time(rowsK))];
                    graphics.Centre(end+1, 1) = plot(ax, span, chartInfo.Target(k) * [1 1], ':', ...
                        'Color', S.ZeroLineColor, 'LineWidth', 1.2, 'HandleVisibility', 'off');
                    graphics.Limits(end+1:end+2, 1) = [ ...
                        plot(ax, span, chartTable.UpperLimit(at(1)) * [1 1], '--', 'Color', coral, ...
                            'LineWidth', 1.2, 'DisplayName', limitText); ...
                        plot(ax, span, chartTable.LowerLimit(at(1)) * [1 1], '--', 'Color', coral, ...
                            'LineWidth', 1.2, 'HandleVisibility', 'off')];
                end
                if numel(graphics.Limits) > 1
                    set(graphics.Limits(2:end), 'HandleVisibility', 'off');
                end
            end
            if ~isempty(graphics.Limits)
                legendHandles(end+1, 1) = graphics.Limits(1);
                legendLabels(end+1, 1) = limitText;
            end
        end
        alarm = chartTable.Alarm;
        alarmText = upper(options.Chart) + " alarm";
        if options.Chart == "shewhart"
            alarmText = "Outside limits";
        end
        if any(alarm)
            alarmRows = chartTable.RowNumber(alarm);
            graphics.Alarms = scatter(ax, time(alarmRows), prediction(alarmRows), ...
                S.MarkerSize * 2.2, coral, 'o', 'LineWidth', 1.4, 'DisplayName', alarmText);
            patworks.plotting.internal.attachDataTips(graphics.Alarms, ...
                {"Sample", string(d.SampleID(alarmRows))}, XLabel=xText, YLabel="Predicted");
            legendHandles(end+1, 1) = graphics.Alarms;
            legendLabels(end+1, 1) = alarmText;
        end
        info.Target = chartInfo.Target;
        info.ReferenceScale = chartInfo.ReferenceScale;
        info.ReferenceCount = chartInfo.ReferenceCount;
        info.SkippedGroups = chartInfo.Skipped;
        info.Lambda = options.Lambda;
        info.LimitMultiplier = options.LimitMultiplier;
        info.Allowance = options.Allowance;
        info.DecisionInterval = options.DecisionInterval;
        info.NumAlarms = nnz(alarm);
        if options.Chart == "cusum"
            cardText = "CUSUM k = " + patworks.plot.internal.formatValue(options.Allowance) + ...
                ", h = " + patworks.plot.internal.formatValue(options.DecisionInterval) + ...
                "  ·  " + info.NumAlarms + " alarms";
        elseif options.Chart == "shewhart" && ~grouped
            cardText = "Centre " + patworks.plot.internal.formatValue(info.Target) + ...
                "  ·  SD " + patworks.plot.internal.formatValue(info.ReferenceScale) + ...
                "  ·  " + info.NumAlarms + " alarms";
        end
    end
    ax.XLimitMethod = 'padded';   % no marker on the frame
    ax.YLimitMethod = 'padded';
    patworks.plotting.internal.includeInLimits(ax, limitLines);

    cardHandle = [];
    if strlength(cardText) > 0   % after the limits: the card looks for the emptiest corner
        cardHandle = patworks.plot.internal.card(ax, cardText);
        graphics.Metrics = cardHandle;
    end
    graphics.Legend = [];
    if numel(legendLabels) > 1
        graphics.Legend = patworks.plotting.internal.enableInteractiveLegend(ax, ...
            legendHandles, cellstr(legendLabels), ...
            'Location', patworks.plot.internal.legendCorner(ax, cardHandle));
    end
    subtitleText = patworks.plot.internal.bSubtitle(options.Subtitle, model, d);
    patworks.plot.internal.finish(ax, options.Title, subtitleText, xText, yText);
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end

function result = controlChart(prediction, order, group, groups, grouped, options, n)
    % One ResidualControlChart per group (one for all rows without GroupBy),
    % fitted on the group's reference rows and run over the group in time order.
    reference = options.ChartReference;
    supplied = ~isempty(reference);
    if ~supplied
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
    numGroups = numel(groups);
    [target, scale, count] = deal(NaN(numGroups, 1));
    segments = cell(numGroups, 1);
    skipped = strings(0, 1);
    parts = cell(numGroups, 1);
    for k = 1:numGroups
        members = order(group(order) == groups(k));
        segments{k} = members;
        m = numel(members);
        if m == 0
            continue
        end
        if grouped && ~supplied
            inReference = members(1:min(m, max(2, ceil(m / 2))));
        else
            inReference = members(reference(members));
        end
        ewma = NaN(m, 1); lowerLimit = NaN(m, 1); upperLimit = NaN(m, 1);
        positive = NaN(m, 1); negative = NaN(m, 1); alarm = false(m, 1);
        chart = patworks.monitoring.ResidualControlChart(Lambda=options.Lambda, ...
            LimitMultiplier=options.LimitMultiplier, Allowance=options.Allowance, ...
            DecisionInterval=options.DecisionInterval);
        fitted = true;
        try
            if isempty(inReference)
                error('patworks:plot:ReferenceScale', 'No reference rows in this group.');
            end
            chart = chart.fit(prediction(inReference), Target=options.Target);
        catch failure
            % The chart raises its own identifier for fewer than two or
            % constant reference values: such a group is skipped too.
            skippable = "patworks:" + ["plot", "monitoring"] + ":ReferenceScale";
            if ~grouped || ~any(string(failure.identifier) == skippable)
                rethrow(failure);
            end
            fitted = false;
            skipped(end+1, 1) = groups(k); %#ok<AGROW>
        end
        if fitted
            values = chart.update(prediction(members));
            ewma = values.EWMA; positive = values.CUSUMPositive; negative = values.CUSUMNegative;
            lowerLimit = values.LowerLimit;
            upperLimit = values.UpperLimit;
            switch options.Chart
                case "ewma"
                    alarm = values.EWMAAlarm;
                case "cusum"
                    alarm = values.CUSUMAlarm;
                    lowerLimit = NaN(m, 1);   % not the CUSUM decision interval
                    upperLimit = NaN(m, 1);
                otherwise   % shewhart individuals chart: fixed limits around the target
                    width = options.LimitMultiplier * chart.ReferenceScale;
                    lowerLimit = repmat(chart.Target - width, m, 1);
                    upperLimit = repmat(chart.Target + width, m, 1);
                    alarm = abs(prediction(members) - chart.Target) > width;
            end
            target(k) = chart.Target;
            scale(k) = chart.ReferenceScale;
            count(k) = chart.CalibrationCount;
        end
        parts{k} = table(members, ewma, lowerLimit, upperLimit, positive, negative, alarm, ...
            'VariableNames', {'RowNumber', 'EWMA', 'LowerLimit', 'UpperLimit', ...
            'CUSUMPositive', 'CUSUMNegative', 'Alarm'});
    end
    result = vertcat(parts{~cellfun(@isempty, parts)});
    if ~grouped
        target = target(1); scale = scale(1); count = count(1);
    end
    result.Properties.UserData = struct('Target', target, 'ReferenceScale', scale, ...
        'ReferenceCount', count, 'Segments', {segments}, 'Skipped', skipped);
end
