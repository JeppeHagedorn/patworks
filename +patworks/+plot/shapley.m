function h = shapley(result, data, options)
    %shapley - Plot Shapley attributions or permutation importance of a model
    %   H = patworks.plot.shapley(R) answers "which variables (or spectral
    %   bands) drive the predictions?". R is the result of
    %   patworks.explain.permutationShapley, patworks.explain.permutationImportance
    %   or patworks.explain.mathworksExplain(...,Method="shapley").
    %
    %   For spectra (more than 30 raw variables) the values are drawn along
    %   the spectral axis: every feature group is a bar spanning its
    %   wavelengths. For few variables (tabular features) horizontal bars
    %   sorted by size are drawn instead, largest on top (Layout= forces
    %   either form).
    %
    %   View="summary" (default) draws the mean absolute Shapley value of
    %   every group over the explained rows (Signed=true adds the signed
    %   mean as a dark line), or the mean score degradation of
    %   permutation importance with its repeat standard deviation.
    %   View="sample" with Sample=<SampleID or row> draws one explained
    %   row's signed Shapley values: positive (raising the prediction)
    %   blue, negative orange, around a grey dotted zero line. Its card
    %   reads base value + sum of values = prediction.
    %
    %   H = patworks.plot.shapley(R,D) takes the axis (and its units), the
    %   sample IDs and the response units from the SpectralData D. D can be
    %   the explained rows (then Sample may be a SampleID) or any data with
    %   the same variables (then Sample is a row number of R.Values).
    %
    %   Shapley values here are empirical interventional values: they
    %   describe the fitted model, not causal effects of the chemistry.
    %
    %   Options:
    %       View      - "summary" (default) or "sample"
    %       Sample    - SampleID (when D holds the explained rows) or row of
    %                   R.Values, for View="sample" (default 1)
    %       Signed    - add the signed mean to the summary (default false)
    %       Layout    - "auto" (default), "axis" or "bars"
    %       Axis      - one coordinate per raw variable (default D's axis)
    %       AxisLabel - axis label with units (default from D)
    %       Units     - prediction units (default D's first response units)
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per feature group (Group, Name, FirstIndex,
    %   LastIndex, Low, High, Value, and SignedMean or StandardDeviation
    %   where drawn); H.Info holds Kind, View, Layout, BaseValue,
    %   Prediction, Sum, AccountingError, Sample, SampleID and NumExplained.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration"); test = d.role("test");
    %       model = fit(patworks.regression.PLS(NumComponents=4), cal);
    %       edges = round(linspace(0, cal.NumVariables, 21));   % 20 windows
    %       groups = arrayfun(@(k) edges(k)+1:edges(k+1), 1:20, UniformOutput=false);
    %       R = patworks.explain.permutationShapley(model, test.X(1:4,:), ...
    %           cal.X(1:12,:), VariableGroups=groups, NumPermutations=16);
    %       patworks.plot.shapley(R, test.rows(1:4));
    %       patworks.plot.shapley(R, test.rows(1:4), View="sample", Sample=2);
    %
    %   See also patworks.explain.permutationShapley,
    %       patworks.explain.permutationImportance, patworks.plot.effects,
    %       patworks.plot.importance
    arguments
        result (1,1) struct
        data = []
        options.View (1,1) string {mustBeMember(options.View, ["summary","sample"])} = "summary"
        options.Sample = []
        options.Signed (1,1) logical = false
        options.Layout (1,1) string {mustBeMember(options.Layout, ["auto","axis","bars"])} = "auto"
        options.Axis double = []
        options.AxisLabel (1,1) string = missing
        options.Units (1,1) string = missing
        options.Title (1,1) string = missing
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    e = readExplanation(result);
    g = numel(e.Groups);
    d = [];
    if ~isempty(data)
        d = patworks.plot.internal.asData(data);
    end
    p = max([e.Groups{:}]);
    if ~isempty(d)
        if d.NumVariables < p
            error('patworks:plot:Data', 'D has %d variables; the explanation uses %d.', d.NumVariables, p);
        end
        p = d.NumVariables;
    end

    % Prediction units and the label of the explained response.
    units = options.Units;
    if ismissing(units)
        units = "";
        if ~isempty(d) && d.NumResponses >= 1
            units = d.ResponseUnits(1);
        end
    end
    unitText = "";
    if strlength(units) > 0
        unitText = " (" + units + ")";
    end

    % What is drawn.
    if options.View == "sample" && e.Kind == "importance"
        error('patworks:plot:View', ...
            'Permutation importance is a global statistic; View="sample" needs a Shapley result.');
    end
    row = NaN;
    sampleID = "";
    signedMean = [];
    spread = [];
    switch e.Kind
        case "importance"
            drawn = e.Importance;
            spread = e.Spread;
            valueText = "Δ " + upper(e.Metric) + " when permuted";
            metricSuffix = metricUnits(e.Metric, units);
            if strlength(metricSuffix) > 0
                valueText = valueText + " (" + strip(metricSuffix) + ")";
            end
            titleText = "Permutation importance";
        otherwise
            if options.View == "summary"
                drawn = mean(abs(e.Values), 1).';
                signedMean = mean(e.Values, 1).';
                valueText = "Mean |Shapley value|" + unitText;
                titleText = "Mean absolute Shapley values";
            else
                [row, sampleID] = resolveSample(options.Sample, d, size(e.Values, 1));
                drawn = e.Values(row, :).';
                valueText = "Shapley value" + unitText;
                titleText = "Shapley values of sample " + sampleID;
            end
    end
    if ~ismissing(options.Title)
        titleText = options.Title;
    end

    % Axis of the raw variables.
    layout = options.Layout;
    if layout == "auto"
        layout = "bars";
        if p > 30
            layout = "axis";
        end
    end
    coordinates = 1:p;
    axisText = "Variable";
    if ~isempty(options.Axis)
        if numel(options.Axis) ~= p || any(~isfinite(options.Axis))
            error('patworks:plot:Axis', 'Axis needs one finite coordinate per raw variable (%d).', p);
        end
        coordinates = reshape(double(options.Axis), 1, []);
    elseif ~isempty(d)
        coordinates = d.Axis;
        axisText = d.axisLabel();
    end
    if ~ismissing(options.AxisLabel)
        axisText = options.AxisLabel;
    end
    cellBounds = [coordinates(1), (coordinates(1:end-1) + coordinates(2:end)) / 2, coordinates(end)];
    first = zeros(g, 1); last = zeros(g, 1); low = zeros(g, 1); high = zeros(g, 1);
    for k = 1:g
        columns = sort(e.Groups{k});
        first(k) = columns(1);
        last(k) = columns(end);
        low(k) = min(coordinates(columns));
        high(k) = max(coordinates(columns));
    end

    S = patworks.plotting.Style;
    tab10 = patworks.plotting.internal.colorMap('tab10');
    blue = tab10(1, :);
    orange = tab10(2, :);
    signColored = options.View == "sample" || e.Kind == "importance";
    graphics = struct('Positive', [], 'Negative', [], 'Bars', [], 'Spread', [], ...
        'SignedMean', [], 'Zero', [], 'Legend', [], 'Metrics', []);
    if layout == "axis"
        [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "spectral", options.Visible);
        [vertices, faces, positive] = bandRectangles(e.Groups, drawn, cellBounds);
        if signColored
            signNames = ["Raises the prediction", "Lowers the prediction"];
            if e.Kind == "importance"
                signNames = ["Score worsens when permuted", "Score improves when permuted"];
            end
            graphics.Positive = drawBands(ax, vertices, faces(positive, :), blue, signNames(1));
            graphics.Negative = drawBands(ax, vertices, faces(~positive, :), orange, signNames(2));
        else
            graphics.Positive = drawBands(ax, vertices, faces, blue, "Mean |value|");
        end
        centres = zeros(g, 1);
        for k = 1:g
            centres(k) = mean(coordinates(e.Groups{k}));
        end
        if ~isempty(spread)
            graphics.Spread = errorbar(ax, centres, drawn, spread, 'LineStyle', 'none', ...
                'Color', [0.25 0.25 0.25], 'CapSize', 4, 'HandleVisibility', 'off');
        end
        if options.Signed && ~isempty(signedMean)
            graphics.SignedMean = plot(ax, centres, signedMean, '-o', 'Color', [0.25 0.25 0.25], ...
                'MarkerFaceColor', [0.25 0.25 0.25], 'MarkerSize', 4, 'LineWidth', 1.2, ...
                'DisplayName', "Signed mean");
        end
        graphics.Zero = yline(ax, 0, ':', 'Color', S.ZeroLineColor, 'HandleVisibility', 'off');
        if max(cellBounds) > min(cellBounds)
            xlim(ax, [min(cellBounds), max(cellBounds)]);
        end
        xText = axisText;
        yText = valueText;
        series = [graphics.Positive; graphics.Negative; graphics.SignedMean];
        if numel(series) > 1
            names = string(get(series, 'DisplayName'));
            graphics.Legend = patworks.plotting.internal.enableInteractiveLegend(ax, ...
                series, cellstr(names), 'Location', 'best');
        end
    else
        [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "wide", options.Visible);
        [~, order] = sort(abs(drawn), 'descend');
        position = (1:g).';
        colors = repmat(blue, g, 1);
        if signColored
            colors(drawn(order) < 0, :) = repmat(orange, nnz(drawn(order) < 0), 1);
        end
        graphics.Bars = barh(ax, position, drawn(order), 0.7, 'FaceColor', 'flat', ...
            'CData', colors, 'EdgeColor', 'none', 'FaceAlpha', 0.9);
        patworks.plotting.internal.attachDataTips(graphics.Bars, {"Group", e.Names(order)}, ...
            XLabel=valueText, YLabel="Rank");
        if ~isempty(spread)
            graphics.Spread = errorbar(ax, drawn(order), position, spread(order), 'horizontal', ...
                'LineStyle', 'none', 'Color', [0.25 0.25 0.25], 'CapSize', 4, 'HandleVisibility', 'off');
        end
        if options.Signed && ~isempty(signedMean)
            graphics.SignedMean = plot(ax, signedMean(order), position, 'o', ...
                'Color', [0.25 0.25 0.25], 'MarkerFaceColor', [0.25 0.25 0.25], 'MarkerSize', 5, ...
                'DisplayName', "Signed mean");
            graphics.Legend = patworks.plotting.internal.enableInteractiveLegend(ax, ...
                [graphics.Bars; graphics.SignedMean], {'Mean |value|', 'Signed mean'}, 'Location', 'best');
        end
        graphics.Zero = xline(ax, 0, ':', 'Color', S.ZeroLineColor, 'HandleVisibility', 'off');
        ax.YDir = 'reverse';
        yticks(ax, position);
        yticklabels(ax, cellstr(e.Names(order)));
        ax.TickLabelInterpreter = 'none';
        ylim(ax, [0.4, g + 0.6]);
        xText = valueText;
        yText = "";
    end

    % Card.
    fmt = @patworks.plot.internal.formatValue;
    total = NaN; base = NaN; prediction = NaN; accounting = NaN;
    cardLines = strings(0, 1);
    switch e.Kind
        case "importance"
            cardLines(end+1) = "Baseline " + upper(e.Metric) + " " + fmt(e.Baseline) + metricSuffix;
        otherwise
            base = e.BaseValue;
            if options.View == "sample"
                total = sum(drawn);
                prediction = e.Prediction(row);
                accounting = base + total - prediction;
                cardLines(end+1) = "Base " + fmt(base) + " + Σ " + fmt(total) + " = " + ...
                    fmt(base + total) + " " + units;
                cardLines(end+1) = "Prediction " + fmt(prediction) + " " + units;
            else
                cardLines(end+1) = "Base value " + fmt(base) + " " + units + "  ·  " + ...
                    string(size(e.Values, 1)) + " explained rows";
            end
    end
    graphics.Metrics = patworks.plot.internal.card(ax, strip(cardLines));

    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        pieces = e.Description;
        if ~isempty(d)
            pieces(end+1) = patworks.plot.internal.describeData(d);
        end
        subtitleText = strjoin(pieces, "  ·  ");
    end
    patworks.plot.internal.finish(ax, titleText, subtitleText, xText, yText);

    data = table((1:g).', e.Names, first, last, low, high, drawn, ...
        'VariableNames', {'Group', 'Name', 'FirstIndex', 'LastIndex', 'Low', 'High', 'Value'});
    if ~isempty(signedMean)
        data.SignedMean = signedMean;
    end
    if ~isempty(spread)
        data.StandardDeviation = spread;
    end
    numExplained = NaN;
    if isfield(e, 'Values')
        numExplained = size(e.Values, 1);
    end
    info = struct('Kind', e.Kind, 'View', options.View, 'Layout', layout, ...
        'BaseValue', base, 'Prediction', prediction, 'Sum', total, ...
        'AccountingError', accounting, 'Sample', row, 'SampleID', sampleID, ...
        'NumExplained', numExplained, 'Values', drawn);
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end

function suffix = metricUnits(metric, units)
    % What follows a value of METRIC: " mg", " (mg)²" for the MSE, nothing
    % for metrics without units (R², RPD, accuracy).
    suffix = "";
    if ~(strlength(units) > 0)
        return
    end
    if any(lower(metric) == ["rmse", "mae", "sep", "syx"])
        suffix = " " + units;
    elseif lower(metric) == "mse"
        suffix = " (" + units + ")²";
    end
end

function e = readExplanation(result)
    % One common form of the supported explanation results.
    if isfield(result, 'Backend') && string(result.Backend) == "MathWorks"
        if ~isfield(result, 'Method') || string(result.Method) ~= "shapley"
            error('patworks:plot:ExplanationResult', ...
                'Only the MathWorks Shapley bridge can be drawn; LIME has no additive attributions.');
        end
        explainer = result.Explainer;
        table0 = explainer.ShapleyValues;
        drawn = table2array(table0(:, 2:end));          % p-by-queries
        p = size(drawn, 1);
        e = struct('Kind', "shapley", 'Values', drawn.', ...
            'BaseValue', double(explainer.Intercept(1)), ...
            'Prediction', double(result.Prediction(:)), ...
            'Groups', {num2cell(1:p).'}, 'Names', string(table0{:, 1}), ...
            'Description', ["MathWorks interventional Shapley", ...
            string(size(explainer.BlackboxFitted, 1)) + " queries"]);
        if size(e.Values, 1) ~= numel(e.Prediction)
            error('patworks:plot:ExplanationResult', 'The Shapley table and predictions disagree in size.');
        end
        return
    end
    if ~isfield(result, 'Groups') || ~isfield(result, 'GroupNames')
        error('patworks:plot:ExplanationResult', ['Supply a result of permutationShapley, ' ...
            'permutationImportance or mathworksExplain(Method="shapley").']);
    end
    groups = reshape(result.Groups, [], 1);
    names = reshape(string(result.GroupNames), [], 1);
    if isfield(result, 'MeanImportance')
        e = struct('Kind', "importance", 'Importance', double(result.MeanImportance(:)), ...
            'Spread', double(result.StandardDeviation(:)), 'Metric', string(result.Metric), ...
            'Baseline', double(result.BaselineScore), 'Groups', {groups}, 'Names', names, ...
            'Description', ["Permutation importance", string(result.Metric), ...
            string(size(result.PermutedScores, 2)) + " repeats"]);
    elseif isfield(result, 'Values') && isfield(result, 'BaseValue')
        e = struct('Kind', "shapley", 'Values', double(result.Values), ...
            'BaseValue', double(result.BaseValue), 'Prediction', double(result.Prediction(:)), ...
            'Groups', {groups}, 'Names', names, ...
            'Description', ["Interventional group Shapley", ...
            string(result.NumPermutations) + " permutations", ...
            string(result.BackgroundCount) + " background rows"]);
    else
        error('patworks:plot:ExplanationResult', ['Supply a result of permutationShapley, ' ...
            'permutationImportance or mathworksExplain(Method="shapley").']);
    end
end

function [row, id] = resolveSample(sample, d, n)
    % Row of R.Values and its display ID from a SampleID or row number.
    if isempty(sample)
        sample = 1;
    end
    ids = string(1:n).';
    if ~isempty(d) && d.NumSamples == n
        ids = string(d.SampleID);
    end
    if isnumeric(sample) && isscalar(sample)
        row = sample;
        if row ~= round(row) || row < 1 || row > n
            error('patworks:plot:Sample', 'Sample must be a row from 1 to %d of the explanation.', n);
        end
    else
        row = find(ids == string(sample), 1);
        if isempty(row) || ~isscalar(string(sample))
            error('patworks:plot:Sample', 'Sample "%s" is not one of the explained rows.', ...
                strjoin(string(sample), ", "));
        end
    end
    id = ids(row);
end

function [vertices, faces, positive] = bandRectangles(groups, drawn, cellBounds)
    % One rectangle per contiguous run of columns in each group.
    vertices = zeros(0, 2);
    faces = zeros(0, 4);
    positive = false(0, 1);
    for k = 1:numel(groups)
        columns = sort(groups{k});
        breaks = [0, find(diff(columns) > 1), numel(columns)];
        for r = 1:numel(breaks) - 1
            members = columns(breaks(r) + 1:breaks(r + 1));
            x0 = cellBounds(members(1));
            x1 = cellBounds(members(end) + 1);
            base = size(vertices, 1);
            vertices = [vertices; x0 0; x1 0; x1 drawn(k); x0 drawn(k)]; %#ok<AGROW>
            faces = [faces; base + (1:4)]; %#ok<AGROW>
            positive = [positive; drawn(k) >= 0]; %#ok<AGROW>
        end
    end
end

function handle = drawBands(ax, vertices, faces, color, name)
    handle = [];
    if isempty(faces)
        return
    end
    handle = patch(ax, 'Faces', faces, 'Vertices', vertices, 'FaceColor', color, ...
        'FaceAlpha', 0.85, 'EdgeColor', [1 1 1], 'LineWidth', 0.5, 'DisplayName', name);
end
