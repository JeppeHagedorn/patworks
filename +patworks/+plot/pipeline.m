function h = pipeline(model, data, options)
    %pipeline - Draw how a fitted model was built, step by step
    %   H = patworks.plot.pipeline(MODEL,D) answers "what happens to the
    %   spectra on their way into the model?". It draws the fitted pipeline
    %   MODEL as a left-to-right flow: a Data box (name, number of spectra,
    %   variables and axis range of the SpectralData D), one box per step
    %   with its name ("SG 15 · d1 · poly 2", "SNV", "Range 1100–1700 nm")
    %   and up to two short lines of settings and of what was learned, and
    %   the model box ("PLS · 5 LV") with the explained X and Y variance.
    %   Arrows between the boxes give the number of variables ("650 → 312
    %   variables"). Under each box, a thumbnail shows the spectra of D at
    %   that stage (pipeline transformThrough); before a selector, the
    %   kept regions are shaded light blue. When D has reference values, a
    %   card under the model box gives RMSEC (RMSECV with Predictions=).
    %   Use it to document or check a model; patworks.plot.preprocessing
    %   draws each stage as a full-size figure.
    %
    %   H = patworks.plot.pipeline(MODEL) draws the boxes only, with the
    %   widths the steps recorded when they were fitted.
    %
    %   MODEL may be a fitted Pipeline, a bare fitted estimator or
    %   transformer (one box), or a Pipeline with nested Pipelines (their
    %   steps are drawn inline under a faint bracket named after the nested
    %   pipeline). Selector boxes (RangeSelector, IndexSelector, VIPSelector,
    %   FoldPLSSelector, ...) show the kept fraction as a small bar;
    %   classifiers (PLSDA, SIMCA, SVMDA) list their classes.
    %
    %   Options:
    %       Thumbnails  - draw the spectra under each box (default true; off
    %                     without D or with Parent)
    %       ColorBy     - colour the thumbnail spectra: "response" (the
    %                     Response, viridis), a response name, a Samples
    %                     column, "role" or one value per sample (default none)
    %       Summary     - "spectra" (default: at most MaxSpectra spectra
    %                     plus the mean) or "mean" (the mean spectrum only)
    %       MaxSpectra  - most spectra per thumbnail (default 40, evenly spaced)
    %       Orientation - "auto" (default: "horizontal", "vertical" above 6
    %                     steps), "horizontal" or "vertical"
    %       Predictions - out-of-fold predictions of D (n-by-q, or a table
    %                     named by response) or a crossValidate result (its
    %                     OutOfFoldPredictions), for RMSECV on the card
    %       Response    - which response the card reports, by column or name
    %                     (default 1); the prediction column is chosen as in
    %                     predicted (an error, never another response, when
    %                     it is absent)
    %       Title, Subtitle - override the texts (defaults: "How the model
    %                     was built" and an automatic summary)
    %       Parent      - existing axes; draws the boxes only (no thumbnails)
    %       Visible     - "on" (default) or "off"
    %
    %   H.Data has one row per box (Stage 0 = data, then each step; Name,
    %   Class, Kind, Group, WidthIn, WidthOut, AxisLow, AxisHigh,
    %   Parameters). H.Info holds NumSteps, NumBoxes, Orientation, Metrics
    %   (N, Name, RMSEC, R2, RMSECV, R2CV, Units), NumGroups and
    %   NumThumbnails. H.Graphics.Thumbnails holds the thumbnail axes.
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       model = fit(patworks.Pipeline({patworks.preprocessing.SavGol(Window=15, ...
    %           PolyOrder=2, Derivative=1), patworks.preprocessing.SNV(), ...
    %           patworks.preprocessing.MeanCenter(), patworks.regression.PLS(NumComponents=4)}), cal);
    %       h = patworks.plot.pipeline(model, cal, ColorBy="response");
    %       h.Data(:, ["Stage", "Name", "WidthIn", "WidthOut"])
    %
    %   See also patworks.Pipeline/summary, patworks.plot.preprocessing,
    %       patworks.plot.searchPath, patworks.plot.regions
    arguments
        model
        data = []
        options.Thumbnails (1,1) logical = true
        options.ColorBy = []
        options.Summary (1,1) string {mustBeMember(options.Summary, ["spectra", "mean"])} = "spectra"
        options.MaxSpectra (1,1) double {mustBeInteger, mustBePositive} = 40
        options.Orientation (1,1) string {mustBeMember(options.Orientation, ...
            ["auto", "horizontal", "vertical"])} = "auto"
        options.Predictions = []
        options.Response {patworks.plot.internal.mustBeResponse} = 1
        options.Title (1,1) string = "How the model was built"
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    if ~isobject(model) || ~isscalar(model) || isa(model, 'patworks.SpectralData')
        error('patworks:plot:Model', 'Supply a fitted Pipeline, estimator or transformer.');
    end
    flat = patworks.plot.internal.pipelineSteps(model);
    numSteps = numel(flat.Steps);
    for k = 1:numSteps
        step = flat.Steps{k};
        if ~isprop(step, 'IsFitted') || ~isequal(step.IsFitted, true)
            error('patworks:plot:NotFitted', ...
                'Step %d (%s) is not fitted; fit the model first and keep the returned value.', ...
                k, class(step));
        end
    end
    d = [];
    if ~isempty(data)
        d = patworks.plot.internal.asData(data);
        firstWidth = recordedWidth(flat.Steps{1}, 'NumFeaturesIn');
        if firstWidth > 0 && firstWidth ~= d.NumVariables
            error('patworks:plot:Data', 'The model expects %d variables but the data have %d.', ...
                firstWidth, d.NumVariables);
        end
    end
    options.Response = patworks.plot.internal.responseIndex(options.Response, d);
    hasModel = flat.IsModel(end);
    numTransforms = numSteps - double(hasModel);

    % ---- what happens to the data at every stage
    stages = traceStages(flat, d, numTransforms);
    units = "";
    if ~isempty(d)
        units = d.AxisUnits;
    end
    infos = cell(1, numSteps);
    for k = 1:numSteps
        infos{k} = patworks.plot.internal.stepInfo(flat.Steps{k}, flat.IsModel(k), ...
            stages(k).Axis, units);
    end
    numBoxes = numSteps + 1;
    boxes = describeBoxes(flat, infos, stages, d);

    % ---- metrics card (regression models with reference values)
    metrics = modelMetrics(model, flat, d, options.Predictions, options.Response);

    % ---- figure and layout
    orientation = options.Orientation;
    if orientation == "auto"
        orientation = "horizontal";
        if numSteps > 6
            orientation = "vertical";
        end
    end
    showThumbs = options.Thumbnails && ~isempty(d) && isempty(options.Parent);
    S = patworks.plotting.Style;
    if isempty(options.Parent)
        figSize = figureSize(orientation, numBoxes, showThumbs);
        [fig, ax] = patworks.plotting.setupFigure(FigSize=figSize, Visible=options.Visible, Mode="default");
        owns = true;
        reserve = 0.85 / figSize(2);
        ax.PositionConstraint = 'innerposition';
        ax.Position = [0.015 0.02 0.97 1 - reserve - 0.03];
        axesInches = [figSize(1) * ax.Position(3), figSize(2) * ax.Position(4)];
    else
        [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "wide", options.Visible);
        axesInches = parentInches(ax);
    end
    hold(ax, 'on');
    xlim(ax, [0 1]);
    ylim(ax, [0 1]);
    ax.XAxis.Visible = 'off';
    ax.YAxis.Visible = 'off';
    ax.XGrid = 'off';
    ax.YGrid = 'off';
    ax.Box = 'off';
    ax.Color = 'none';
    try
        disableDefaultInteractivity(ax);
    catch
    end
    layout = layoutBoxes(numBoxes, orientation, showThumbs, flat.Group);

    tab10 = patworks.plotting.internal.colorMap('tab10');
    blue = tab10(1, :);
    graphics = struct('Boxes', gobjects(numBoxes, 1), 'Names', gobjects(numBoxes, 1), ...
        'Parameters', gobjects(0, 1), 'KeptBars', gobjects(0, 1), 'Arrows', [], 'ArrowHeads', [], ...
        'ArrowLabels', gobjects(0, 1), 'Groups', gobjects(0, 1), 'GroupLabels', gobjects(0, 1), ...
        'Thumbnails', gobjects(0, 1), 'Captions', gobjects(0, 1), 'Regions', gobjects(0, 1), ...
        'Metrics', []);

    % ---- fonts that fit the boxes
    boxInches = layout.Box(1, 3) * axesInches(1);
    nameChars = max(strlength([boxes.Name]));
    lineChars = max([strlength([boxes.Lines]), 12]);
    nameFont = min(11, max(7, floor(72 * 0.92 * boxInches / (0.62 * max(nameChars, 1)))));
    lineFont = min(9, max(6.5, floor(2 * 72 * 0.92 * boxInches / (0.55 * lineChars)) / 2));
    textColor = [0.13 0.13 0.15];
    mutedColor = [0.36 0.37 0.40];

    % ---- boxes
    for b = 1:numBoxes
        r = layout.Box(b, :);
        switch boxes(b).Kind
            case "model"
                faceColor = 0.86 * [1 1 1] + 0.14 * blue;
                edgeColor = blue;
                edgeWidth = 1.6;
            case "data"
                faceColor = [0.95 0.96 0.98];
                edgeColor = [0.47 0.50 0.56];
                edgeWidth = 1.0;
            otherwise
                faceColor = [0.975 0.975 0.975];
                edgeColor = [0.60 0.62 0.66];
                edgeWidth = 1.0;
        end
        graphics.Boxes(b) = rectangle(ax, 'Position', r, 'Curvature', [0.12 0.22], ...
            'FaceColor', faceColor, 'EdgeColor', edgeColor, 'LineWidth', edgeWidth);
        isSelector = boxes(b).Kind == "selector" && isfinite(boxes(b).KeptFraction);
        levels = [0.68 0.41 0.17];
        if isSelector
            levels = [0.73 0.49 0.28];
        end
        graphics.Names(b) = text(ax, r(1) + r(3) / 2, r(2) + levels(1) * r(4), boxes(b).Name, ...
            'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle', 'FontName', S.FontName, ...
            'FontSize', nameFont, 'FontWeight', 'bold', 'Color', textColor, 'Interpreter', 'none');
        boxLines = boxes(b).Lines;
        for j = 1:numel(boxLines)
            graphics.Parameters(end+1, 1) = text(ax, r(1) + r(3) / 2, r(2) + levels(j + 1) * r(4), ...
                boxLines(j), 'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle', ...
                'FontName', S.FontName, 'FontSize', lineFont, 'Color', mutedColor, 'Interpreter', 'none');
        end
        if isSelector
            barX = r(1) + 0.12 * r(3);
            barW = 0.76 * r(3);
            barY = r(2) + 0.07 * r(4);
            barH = 0.07 * r(4);
            graphics.KeptBars(end+1, 1) = rectangle(ax, 'Position', [barX barY barW barH], ...
                'FaceColor', [0.88 0.89 0.91], 'EdgeColor', 'none');
            graphics.KeptBars(end+1, 1) = rectangle(ax, 'Position', ...
                [barX barY max(barW * boxes(b).KeptFraction, eps) barH], ...
                'FaceColor', blue, 'EdgeColor', 'none');
        end
    end

    % ---- arrows with the number of variables
    [shaftX, shaftY, headX, headY, labelSpecs] = arrowGeometry(layout, boxes, orientation);
    if ~isempty(shaftX)
        graphics.Arrows = plot(ax, shaftX, shaftY, '-', 'Color', [0.35 0.36 0.40], 'LineWidth', 1.3, ...
            'HandleVisibility', 'off');
        graphics.ArrowHeads = patch(ax, 'XData', headX, 'YData', headY, 'FaceColor', [0.35 0.36 0.40], ...
            'EdgeColor', 'none', 'HandleVisibility', 'off');
    end
    for j = 1:numel(labelSpecs)
        spec = labelSpecs(j);
        graphics.ArrowLabels(end+1, 1) = text(ax, spec.X, spec.Y, spec.Text, ...
            'HorizontalAlignment', spec.HAlign, 'VerticalAlignment', spec.VAlign, ...
            'FontName', S.FontName, 'FontSize', max(6.5, lineFont - 1), 'Color', mutedColor, ...
            'Interpreter', 'none');
    end

    % ---- brackets for nested pipelines
    for g = 1:numel(flat.GroupNames)
        members = find(flat.Group == g) + 1;   % box index = step + 1
        if isempty(members)
            continue
        end
        first = layout.Box(members(1), :);
        last = layout.Box(members(end), :);
        if orientation == "horizontal"
            xl = first(1) - 0.006; xr = last(1) + last(3) + 0.006;
            top = first(2) + first(4);
            yb = top + 0.015; yt = top + 0.035;
            graphics.Groups(end+1, 1) = plot(ax, [xl xl xr xr], [yb yt yt yb], '-', ...
                'Color', [0.70 0.71 0.74], 'LineWidth', 1.0, 'HandleVisibility', 'off');
            graphics.GroupLabels(end+1, 1) = text(ax, (xl + xr) / 2, yt + 0.006, flat.GroupNames(g), ...
                'HorizontalAlignment', 'center', 'VerticalAlignment', 'bottom', 'FontName', S.FontName, ...
                'FontSize', max(7, lineFont), 'FontAngle', 'italic', 'Color', mutedColor, 'Interpreter', 'none');
        else
            xr = first(1) - 0.008; xl = first(1) - 0.025;
            yt = first(2) + first(4); yb = last(2);
            graphics.Groups(end+1, 1) = plot(ax, [xr xl xl xr], [yt yt yb yb], '-', ...
                'Color', [0.70 0.71 0.74], 'LineWidth', 1.0, 'HandleVisibility', 'off');
            graphics.GroupLabels(end+1, 1) = text(ax, xl - 0.006, (yt + yb) / 2, flat.GroupNames(g), ...
                'Rotation', 90, 'HorizontalAlignment', 'center', 'VerticalAlignment', 'bottom', ...
                'FontName', S.FontName, 'FontSize', max(7, lineFont), 'FontAngle', 'italic', ...
                'Color', mutedColor, 'Interpreter', 'none');
        end
    end

    % ---- metrics card under (or beside) the model box
    card = metricsLines(metrics);
    if ~isempty(card)
        r = layout.Box(end, :);
        if orientation == "horizontal"
            anchor = [r(1) + r(3) / 2, r(2) - 0.05];
            alignment = {'HorizontalAlignment', 'center', 'VerticalAlignment', 'top'};
        else
            anchor = [layout.ThumbX(1), r(2) + r(4) / 2];
            alignment = {'HorizontalAlignment', 'left', 'VerticalAlignment', 'middle'};
        end
        graphics.Metrics = text(ax, anchor(1), anchor(2), card, alignment{:}, ...
            'FontName', S.FontName, 'FontSize', S.AnnotationFontSize, 'Color', [0.25 0.25 0.25], ...
            'Interpreter', 'none', 'Tag', 'PATworksMetricsBox');
    end

    % ---- thumbnails of the spectra at every stage
    colorText = "";
    if showThumbs
        spec = struct('Kind', "none", 'Values', [], 'Groups', strings(0, 1), 'Label', "");
        colorBy = options.ColorBy;
        if (isstring(colorBy) || ischar(colorBy)) && isscalar(string(colorBy)) && ...
                lower(string(colorBy)) == "response"
            colorBy = "y";
            if ~isempty(d) && d.NumResponses >= options.Response
                colorBy = d.ResponseNames(options.Response);
            end
        end
        if ~isempty(colorBy)
            spec = patworks.plot.internal.colorSpec(d, colorBy);
            if strlength(spec.Label) > 0
                colorText = "spectra coloured by " + spec.Label;
            end
        end
        rows = unique(round(linspace(1, d.NumSamples, min(d.NumSamples, options.MaxSpectra))));
        colors = lineColors(spec, rows);
        axesPosition = ax.Position;
        for s = 1:numTransforms + 1
            r = layout.Thumb(s, :);
            position = [axesPosition(1) + r(1) * axesPosition(3), axesPosition(2) + r(2) * axesPosition(4), ...
                r(3) * axesPosition(3), r(4) * axesPosition(4)];
            mask = [];
            if s <= numTransforms && infos{s}.Kind == "selector"
                mask = reshape(logical(flat.Steps{s}.getSupport()), 1, []);
            end
            [thumb, region] = drawThumbnail(fig, position, stages(s), ...
                rows, colors, options.Summary, mask, blue);
            graphics.Thumbnails(end+1, 1) = thumb;
            if ~isempty(region)
                graphics.Regions(end+1, 1) = region;
            end
            caption = rangeText(stages(s), units);
            graphics.Captions(end+1, 1) = text(ax, layout.Caption(s, 1), layout.Caption(s, 2), caption, ...
                'HorizontalAlignment', layout.CaptionAlign, 'VerticalAlignment', 'middle', ...
                'FontName', S.FontName, 'FontSize', max(6.5, lineFont - 1), 'Color', mutedColor, ...
                'Interpreter', 'none');
        end
        fig.CurrentAxes = ax;
    end

    % ---- texts
    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        pieces = patworks.plot.internal.describeModel(model);
        if ~isempty(d)
            pieces(end+1) = patworks.plot.internal.describeData(d);
        end
        if strlength(colorText) > 0
            pieces(end+1) = colorText;
        end
        subtitleText = strjoin(pieces(strlength(pieces) > 0), "  ·  ");
    end
    patworks.plot.internal.finish(ax, options.Title, subtitleText);
    ax.Title.Visible = 'on';
    ax.Subtitle.Visible = 'on';

    groupNames = strings(numBoxes, 1);
    for k = 1:numSteps
        if flat.Group(k) > 0
            groupNames(k + 1) = flat.GroupNames(flat.Group(k));
        end
    end
    parameterText = strings(numBoxes, 1);
    for b = 1:numBoxes
        if ~isempty(boxes(b).Lines)
            parameterText(b) = strjoin(boxes(b).Lines, "; ");
        end
    end
    table0 = table((0:numSteps).', [boxes.Name].', [boxes.Class].', [boxes.Kind].', groupNames, ...
        [boxes.WidthIn].', [boxes.WidthOut].', [boxes.AxisLow].', [boxes.AxisHigh].', parameterText, ...
        'VariableNames', {'Stage', 'Name', 'Class', 'Kind', 'Group', 'WidthIn', 'WidthOut', ...
        'AxisLow', 'AxisHigh', 'Parameters'});
    info = struct('NumSteps', numSteps, 'NumBoxes', numBoxes, 'Orientation', orientation, ...
        'Metrics', metrics, 'NumGroups', numel(flat.GroupNames), ...
        'NumThumbnails', numel(graphics.Thumbnails), 'HasModel', hasModel);
    h = patworks.plot.Plot(fig, ax, graphics, table0, info, owns);
end

% ======================================================================
function stages = traceStages(flat, d, numTransforms)
    % Spectra, axis and widths entering every step (stage k = input of
    % step k; stage numTransforms + 1 = input of the model).
    numSteps = numel(flat.Steps);
    template = struct('X', [], 'Mean', [], 'Axis', [], 'AxisKnown', false, ...
        'WidthIn', NaN, 'WidthOut', NaN);
    stages = repmat(template, 1, numSteps + 1);
    if isempty(d)
        firstWidth = recordedWidth(flat.Steps{1}, 'NumFeaturesIn');
        for k = 1:numSteps
            step = flat.Steps{k};
            stages(k).WidthIn = positiveOrNaN(recordedWidth(step, 'NumFeaturesIn'));
            if k == 1
                stages(k).WidthOut = positiveOrNaN(firstWidth);   % the data box
            end
            stages(k + 1).WidthOut = positiveOrNaN(recordedWidth(step, 'NumFeaturesOut'));
        end
        return
    end
    X = d.X;
    metadata = d.metadata();
    axisValues = d.Axis;
    stages(1).X = X;
    stages(1).Mean = mean(X, 1);
    stages(1).Axis = axisValues;
    stages(1).AxisKnown = true;
    stages(1).WidthOut = size(X, 2);
    for k = 1:numSteps
        step = flat.Steps{k};
        stages(k).WidthIn = size(X, 2);
        if k > numTransforms
            stages(k + 1).WidthOut = positiveOrNaN(recordedWidth(step, 'NumFeaturesOut'));
            break
        end
        stepPipe = patworks.Pipeline.fromFittedSteps(flat.Steps(k));
        [X, metadata] = stepPipe.transformThrough(X, 1, Metadata=metadata);
        known = stages(k).AxisKnown;
        if isfield(metadata, 'XAxis') && numel(metadata.XAxis) == size(X, 2)
            axisValues = double(reshape(metadata.XAxis, 1, []));
        elseif size(X, 2) ~= numel(axisValues)
            axisValues = 1:size(X, 2);
            known = false;
        end
        stages(k + 1).X = X;
        stages(k + 1).Mean = mean(X, 1);
        stages(k + 1).Axis = axisValues;
        stages(k + 1).AxisKnown = known;
        stages(k + 1).WidthOut = size(X, 2);
    end
end

function value = recordedWidth(step, name)
    % The step's NumFeaturesIn/NumFeaturesOut, or NaN when it records none
    % (wrappers such as BiasCorrectedRegressor have no NumFeaturesOut).
    value = NaN;
    if isprop(step, name)
        value = step.(name);
    end
end

function value = positiveOrNaN(value)
    if ~(isnumeric(value) && isscalar(value) && value > 0)
        value = NaN;
    end
    value = double(value);
end

function boxes = describeBoxes(flat, infos, stages, d)
    % Name, kind, text lines and widths of the data box and every step box.
    numSteps = numel(flat.Steps);
    template = struct('Name', "", 'Class', "", 'Kind', "", 'Lines', strings(1, 0), ...
        'WidthIn', NaN, 'WidthOut', NaN, 'AxisLow', NaN, 'AxisHigh', NaN, 'KeptFraction', NaN);
    boxes = repmat(template, 1, numSteps + 1);
    first = stages(1);
    data = template;
    data.Kind = "data";
    data.WidthIn = first.WidthOut;
    data.WidthOut = first.WidthOut;
    if isempty(d)
        data.Name = "Input";
        data.Class = "";
        if isfinite(first.WidthOut)
            data.Lines = first.WidthOut + " variables";
        end
    else
        data.Name = "Data";
        if strlength(d.Name) > 0
            data.Name = d.Name;
        end
        data.Class = "patworks.SpectralData";
        data.Lines = sprintf("%d spectra · %d variables", d.NumSamples, d.NumVariables);
        data.AxisLow = min(d.Axis);
        data.AxisHigh = max(d.Axis);
        data.Lines(end+1) = rangeText(first, d.AxisUnits);
    end
    boxes(1) = data;
    for k = 1:numSteps
        info = infos{k};
        box = template;
        box.Name = info.Name;
        box.Class = info.Class;
        box.Kind = info.Kind;
        box.WidthIn = stages(k).WidthIn;
        box.WidthOut = stages(k + 1).WidthOut;
        if info.Kind == "model"
            boxLines = [info.Explained, info.Classes];
            if strlength(info.Classes) == 0
                boxLines(2) = info.Extra;
            end
        else
            boxLines = [info.Extra, info.Learned];
            if stages(k + 1).AxisKnown && ~isempty(stages(k + 1).Axis)
                box.AxisLow = min(stages(k + 1).Axis);
                box.AxisHigh = max(stages(k + 1).Axis);
            end
        end
        boxLines = boxLines(strlength(boxLines) > 0);
        box.Lines = shorten(boxLines, 38);
        if info.Kind == "selector" && box.WidthIn > 0
            box.KeptFraction = flat.Steps{k}.NumFeaturesOut / flat.Steps{k}.NumFeaturesIn;
        end
        boxes(k + 1) = box;
    end
end

function textLines = shorten(textLines, limit)
    textLines = reshape(string(textLines), 1, []);
    textLines = textLines(1:min(2, numel(textLines)));
    for j = 1:numel(textLines)
        if strlength(textLines(j)) > limit
            textLines(j) = extractBefore(textLines(j), limit) + "…";
        end
    end
end

function label = rangeText(stage, units)
    % "1100–2498 nm" on a known axis, else "312 variables".
    label = "";
    if isempty(stage.Axis)
        return
    end
    if stage.AxisKnown
        label = axisValueText(min(stage.Axis)) + char(8211) + axisValueText(max(stage.Axis));
        if strlength(units) > 0
            label = label + " " + units;
        end
    else
        label = numel(stage.Axis) + " variables";
    end
end

function label = axisValueText(value)
    if abs(value - round(value)) < 1e-9 * max(1, abs(value))
        label = string(sprintf('%d', round(value)));
    else
        label = string(sprintf('%.5g', value));
    end
end

function metrics = modelMetrics(model, flat, d, predictions, r)
    % RMSEC (or RMSEP for a test set) and RMSECV of a regression model.
    metrics = struct('N', NaN, 'Name', "", 'RMSEC', NaN, 'R2', NaN, 'RMSECV', NaN, ...
        'R2CV', NaN, 'Units', "");
    if ~isempty(predictions)
        if isstruct(predictions) && isscalar(predictions) && isfield(predictions, 'OutOfFoldPredictions')
            predictions = predictions.OutOfFoldPredictions;
        end
        if ~(isnumeric(predictions) || istable(predictions)) || isempty(d) || ...
                size(predictions, 1) ~= d.NumSamples
            error('patworks:plot:Predictions', ['Predictions must hold one row of out-of-fold ' ...
                'predictions per sample of the data (or be a crossValidate result).']);
        end
    end
    estimator = flat.Steps{end};
    if ~flat.IsModel(end) || isempty(d) || d.NumResponses < r || isprop(estimator, 'Classes') || ...
            ~ismethod(estimator, 'predict')
        return
    end
    try
        fitted = patworks.plot.internal.bPredict(model, d, r);
    catch failure
        if failure.identifier == "patworks:plot:ResponseMismatch"
            rethrow(failure);   % never report another response's error
        end
        return
    end
    reference = d.Y(:, r);
    keep = isfinite(reference) & isfinite(fitted);
    if nnz(keep) < 2
        return
    end
    s = patworks.regression.internal.predictionMetrics(reference(keep), fitted(keep));
    metrics.N = nnz(keep);
    metrics.Name = "RMSEC";
    if ismember('Role', d.Samples.Properties.VariableNames)
        roles = unique(lower(string(d.Samples.Role)));
        if isscalar(roles) && any(roles == ["test", "prediction", "external"])
            metrics.Name = "RMSEP";
        elseif isscalar(roles) && any(roles == ["validation", "val"])
            metrics.Name = "RMSEV";
        end
    end
    metrics.RMSEC = s.RMSE;
    metrics.R2 = s.R2;
    metrics.Units = d.ResponseUnits(r);
    if ~isempty(predictions)
        cv = patworks.plot.internal.bPredict(predictions, d, r);
        keep = isfinite(reference) & isfinite(cv);
        if nnz(keep) >= 2
            c = patworks.regression.internal.predictionMetrics(reference(keep), cv(keep));
            metrics.RMSECV = c.RMSE;
            metrics.R2CV = c.R2;
        end
    end
end

function cardLines = metricsLines(metrics)
    cardLines = strings(0, 1);
    if ~isfinite(metrics.RMSEC)
        return
    end
    fmt = @(v) patworks.plot.internal.formatValue(v);
    unit = "";
    if strlength(metrics.Units) > 0
        unit = " " + metrics.Units;
    end
    % Short lines: the last box stands at the edge of the figure.
    cardLines(end+1, 1) = metrics.Name + " " + fmt(metrics.RMSEC) + unit;
    cardLines(end+1, 1) = "R² " + fmt(metrics.R2);
    if isfinite(metrics.RMSECV)
        cardLines(end+1, 1) = "RMSECV " + fmt(metrics.RMSECV) + unit;
        cardLines(end+1, 1) = "R² (CV) " + fmt(metrics.R2CV);
    end
    cardLines(end+1, 1) = "n = " + metrics.N;
end

function size0 = figureSize(orientation, numBoxes, showThumbs)
    if orientation == "horizontal"
        figWidth = min(18, max(8.6, 2.0 * numBoxes + 0.6));
        figHeight = 3.8;
        if showThumbs
            figHeight = 5.4;
        end
    else
        figWidth = 8.6;
        if ~showThumbs
            figWidth = 6.4;
        end
        figHeight = min(22, max(5.0, 1.05 * numBoxes + 1.3));
    end
    size0 = [figWidth figHeight];
end

function inches = parentInches(ax)
    % Size of a caller's axes in inches (for font sizes); a guess if unknown.
    inches = [6 4];
    try
        units = ax.Units;
        ax.Units = 'inches';
        position = ax.Position;
        ax.Units = units;
        if all(position(3:4) > 0)
            inches = position(3:4);
        end
    catch
    end
end

function layout = layoutBoxes(numBoxes, orientation, showThumbs, group)
    % Box rectangles, thumbnail rectangles and caption anchors in [0,1] units.
    gapRatio = 0.42;
    layout = struct('Box', zeros(numBoxes, 4), 'Thumb', zeros(numBoxes, 4), ...
        'Caption', zeros(numBoxes, 2), 'CaptionAlign', 'center', 'ThumbX', 0.47, ...
        'Gap', 0, 'Orientation', orientation);
    if orientation == "horizontal"
        margin = 0.01;
        boxW = (1 - 2 * margin) / (numBoxes + gapRatio * (numBoxes - 1));
        gap = gapRatio * boxW;
        boxY = 0.40; boxH = 0.34;
        if any(group > 0)
            boxH = 0.30;
        end
        if showThumbs
            boxY = 0.56; boxH = 0.30;
        end
        for b = 1:numBoxes
            x = margin + (b - 1) * (boxW + gap);
            layout.Box(b, :) = [x boxY boxW boxH];
            layout.Thumb(b, :) = [x + 0.05 * boxW, 0.13, 0.90 * boxW, 0.34];
            layout.Caption(b, :) = [x + boxW / 2, 0.075];
        end
        layout.CaptionAlign = 'center';
    else
        margin = 0.01;
        boxX = 0.07; boxW = 0.36;
        if ~showThumbs
            boxW = 0.50;
        end
        boxH = (1 - 2 * margin) / (numBoxes + gapRatio * (numBoxes - 1));
        gap = gapRatio * boxH;
        for b = 1:numBoxes
            y = 1 - margin - b * boxH - (b - 1) * gap;
            layout.Box(b, :) = [boxX y boxW boxH];
            layout.Thumb(b, :) = [0.47, y + 0.08 * boxH, 0.36, 0.84 * boxH];
            layout.Caption(b, :) = [0.845, y + boxH / 2];
        end
        layout.CaptionAlign = 'left';
        layout.ThumbX = boxX + boxW + 0.04;
    end
    layout.Gap = gap;
end

function [shaftX, shaftY, headX, headY, labels] = arrowGeometry(layout, boxes, orientation)
    % One NaN-separated line for all shafts, one patch for all heads.
    numBoxes = size(layout.Box, 1);
    shaftX = NaN(1, 0); shaftY = NaN(1, 0);
    headX = zeros(3, 0); headY = zeros(3, 0);
    labels = struct('X', {}, 'Y', {}, 'Text', {}, 'HAlign', {}, 'VAlign', {});
    gap = layout.Gap;
    for b = 1:numBoxes - 1
        r = layout.Box(b, :);
        next = layout.Box(b + 1, :);
        label = widthText(boxes(b));
        if orientation == "horizontal"
            x1 = r(1) + r(3) + 0.10 * gap;
            x2 = next(1) - 0.10 * gap;
            y = r(2) + r(4) / 2;
            len = min(0.35 * (x2 - x1), 0.02);
            shaftX = [shaftX, x1, x2 - len, NaN]; %#ok<AGROW>
            shaftY = [shaftY, y, y, NaN]; %#ok<AGROW>
            headX(:, end+1) = [x2; x2 - len; x2 - len]; %#ok<AGROW>
            headY(:, end+1) = [y; y + 0.022; y - 0.022]; %#ok<AGROW>
            if strlength(label) > 0
                labels(end+1) = struct('X', (x1 + x2) / 2, 'Y', y + 0.035, ...
                    'Text', [label; "variables"], 'HAlign', 'center', 'VAlign', 'bottom'); %#ok<AGROW>
            end
        else
            y1 = r(2) - 0.10 * gap;
            y2 = next(2) + next(4) + 0.10 * gap;
            x = r(1) + r(3) / 2;
            len = min(0.35 * (y1 - y2), 0.02);
            shaftX = [shaftX, x, x, NaN]; %#ok<AGROW>
            shaftY = [shaftY, y1, y2 + len, NaN]; %#ok<AGROW>
            headX(:, end+1) = [x; x - 0.010; x + 0.010]; %#ok<AGROW>
            headY(:, end+1) = [y2; y2 + len; y2 + len]; %#ok<AGROW>
            if strlength(label) > 0
                labels(end+1) = struct('X', x + 0.02, 'Y', (y1 + y2) / 2, ...
                    'Text', label + " variables", 'HAlign', 'left', 'VAlign', 'middle'); %#ok<AGROW>
            end
        end
    end
end

function label = widthText(box)
    % "650" when the step keeps the width, "650 → 312" when it changes it.
    label = "";
    if ~isfinite(box.WidthOut)
        return
    end
    label = string(box.WidthOut);
    if isfinite(box.WidthIn) && box.WidthIn ~= box.WidthOut
        label = box.WidthIn + " " + char(8594) + " " + box.WidthOut;
    end
end

function colors = lineColors(spec, rows)
    % One RGBA row per drawn spectrum.
    count = numel(rows);
    switch spec.Kind
        case "continuous"
            map = patworks.plotting.internal.colorMap('viridis');
            values = spec.Values;
            low = min(values); high = max(values);
            position = ones(count, 1);
            if high > low
                position = round(1 + (values(rows) - low) / (high - low) * (size(map, 1) - 1));
            end
            position(~isfinite(values(rows))) = NaN;   % also when all present values are equal
            absent = ~isfinite(position);
            position(absent) = 1;
            colors = [map(position, :), repmat(0.75, count, 1)];
            colors(absent, 1:3) = repmat(patworks.plot.internal.missingColor(), nnz(absent), 1);
        case "categorical"
            colors = zeros(count, 4);
            colors(:, 4) = 0.6;
            extra = 0;
            for k = 1:numel(spec.Groups)
                color = patworks.plot.internal.roleStyle(spec.Groups(k), extra + 1, spec.Groups);
                if ~patworks.plot.internal.isStandardRole(spec.Groups(k))
                    extra = extra + 1;
                end
                members = spec.Values(rows) == spec.Groups(k);
                colors(members, 1:3) = repmat(color, nnz(members), 1);
            end
        otherwise
            tab10 = patworks.plotting.internal.colorMap('tab10');
            opacity = min(0.6, max(0.18, 8 / max(count, 1)));
            colors = repmat([tab10(1, :), opacity], count, 1);
    end
end

function [thumb, region] = drawThumbnail(fig, position, stage, rows, colors, summaryMode, mask, blue)
    % A small axes with the spectra (one plot call), the mean and kept regions.
    thumb = axes(fig, 'Units', 'normalized', 'Position', position);
    region = [];
    hold(thumb, 'on');
    thumb.Box = 'on';
    thumb.XTick = [];
    thumb.YTick = [];
    thumb.XColor = [0.80 0.80 0.82];
    thumb.YColor = [0.80 0.80 0.82];
    thumb.Color = 'white';
    thumb.LineWidth = 0.75;
    thumb.Tag = 'PATworksPipelineThumbnail';
    try
        disableDefaultInteractivity(thumb);
    catch
    end
    x = stage.Axis;
    if isempty(x) || isempty(stage.X)
        return
    end
    Y = stage.X(rows, :);
    values = stage.Mean;
    if summaryMode == "spectra"
        values = [Y(:); values(:)];
    end
    values = values(isfinite(values));
    low = min(values); high = max(values);
    if isempty(low) || ~(high > low)
        low = -1; high = 1;
    end
    margin = 0.06 * (high - low);
    ylim(thumb, [low - margin, high + margin]);
    if max(x) > min(x)
        xlim(thumb, [min(x) max(x)]);
    end
    if ~isempty(mask) && numel(mask) == numel(x) && any(mask) && ~all(mask)
        changes = diff([0, double(mask), 0]);
        first = find(changes == 1);
        last = find(changes == -1) - 1;
        leftEdge = ([x(1), x(1:end-1)] + x) / 2;
        rightEdge = ([x(2:end), x(end)] + x) / 2;
        lo = leftEdge(first); hi = rightEdge(last);
        y0 = low - margin; y1 = high + margin;
        region = patch(thumb, 'XData', [lo; hi; hi; lo], ...
            'YData', repmat([y0; y0; y1; y1], 1, numel(lo)), 'FaceColor', blue, ...
            'FaceAlpha', 0.20, 'EdgeColor', 'none', 'HandleVisibility', 'off');
    end
    if summaryMode == "spectra" && size(Y, 2) > 1
        spectra = plot(thumb, x, Y.', 'LineWidth', 0.6);
        set(spectra, {'Color'}, num2cell(colors, 2));
    end
    if numel(x) > 1
        plot(thumb, x, stage.Mean, '-', 'Color', [0.12 0.12 0.14], 'LineWidth', 1.3);
    end
end
