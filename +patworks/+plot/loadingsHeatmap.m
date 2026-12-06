function h = loadingsHeatmap(model, data, options)
    %loadingsHeatmap - Plot loadings of many components as a variables-by-components map
    %   H = patworks.plot.loadingsHeatmap(MODEL) answers "where along the
    %   spectrum is each component active, and with which sign?" for many
    %   components at once. It draws the X loadings of a fitted PCA, PLS,
    %   PLSDA or pipeline ending in one as a colour map: the spectral axis
    %   on x, one row per component on y (PC1/LV1 at the top), on an
    %   orange-white-blue scale centred at zero with symmetric limits
    %   (negative orange, positive blue). Use loadings to read the shape of
    %   up to three components as lines, and this view to compare up to ten.
    %
    %   H = patworks.plot.loadingsHeatmap(MODEL,D) takes the axis (with its
    %   units) from the SpectralData D the model was fitted on, routed
    %   through the pipeline's preprocessing, as in plot.loadings. Without
    %   D the axis comes from the model's fitted feature schema, else 1..p.
    %
    %   Options:
    %       Kind       - "loadings" (default; PCA components, PLS
    %                    XLoadings) or "weights" (PLS XWeights)
    %       Components - components to draw (default all, at most the
    %                    first 10)
    %       Normalize  - "none" (default) or "component": divide each
    %                    component by its largest absolute value, so
    %                    components with little variance stay readable
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per component (Component, Label, Values: the
    %   drawn 1-by-p row, Scale: the divisor applied, 1 without
    %   normalisation). H.Info holds Kind, Components, Axis, Normalize,
    %   Matrix (the drawn k-by-p matrix, = the image CData), ColorLimits
    %   ([-m m], m the largest absolute drawn value) and the explained X
    %   (and Y) variance in percent.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
    %           patworks.decomposition.PCA(NumComponents=6)}), cal);
    %       patworks.plot.loadingsHeatmap(model, cal, Normalize="component");
    %
    %   Notes:
    %       A separate function rather than a Style option of plot.loadings:
    %       the views answer different questions and have different
    %       defaults (all components here, three lines there).
    %       The sign of a component is arbitrary; compare patterns, not
    %       colours, between models.
    %       Unevenly spaced axes are drawn cell by cell at their true
    %       positions.
    %
    %   See also patworks.plot.loadings, patworks.plot.biplot,
    %       patworks.plot.correlationLoadings, patworks.plot.landscape
    arguments
        model
        data = []
        options.Kind (1,1) string {mustBeMember(options.Kind, ["loadings","weights"])} = "loadings"
        options.Components double {mustBeInteger, mustBePositive} = []
        options.Normalize (1,1) string {mustBeMember(options.Normalize, ["none","component"])} = "none"
        options.Title (1,1) string = missing
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    patworks.plot.internal.requireFitted(model);
    [modelText, estimator, prep] = patworks.plot.internal.describeModel(model);
    P = patworks.plot.internal.latentLoadings(estimator, options.Kind);
    A = size(P, 2);
    c = reshape(options.Components, 1, []);
    if isempty(c)
        c = 1:min(A, 10);
    end
    if any(c > A)
        error('patworks:plot:Components', 'The model has %d components.', A);
    end
    k = numel(c);
    [axisValues, axisText, d] = patworks.plot.internal.aModelAxis(estimator, prep, data);
    axisValues = double(reshape(axisValues, 1, []));
    [xPercent, yPercent, prefix] = patworks.plot.internal.aExplained(estimator, c);
    rowLabels = prefix + string(c);
    for j = 1:k
        if numel(xPercent) >= c(j)
            rowLabels(j) = rowLabels(j) + sprintf(" (%.1f %%)", xPercent(c(j)));
        end
    end

    M = P(:, c).';
    scale = ones(k, 1);
    if options.Normalize == "component"
        scale = max(abs(M), [], 2);
        scale(~(scale > 0)) = 1;
        M = M ./ scale;
    end
    top = max(abs(M(:)));
    if isempty(top) || ~isfinite(top) || top == 0
        top = 1;
    end
    limits = [-top top];

    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "spectral", options.Visible);
    patworks.plotting.internal.styleAxes(ax, Mode="image");
    grid(ax, 'off');
    S = patworks.plotting.Style;
    graphics = struct();
    xEdges = pixelEdges(axisValues);
    if isUniform(axisValues)
        graphics.Image = imagesc(ax, axisValues([1 end]), [1 k], M);
    else
        % Unevenly spaced axis: one flat-coloured cell per value. Face
        % (i,j) takes the colour of vertex (i,j); the last row and column
        % of vertex data are padding.
        [gx, gy] = meshgrid(xEdges, 0.5:1:k + 0.5);
        colorData = NaN(k + 1, numel(axisValues) + 1);
        colorData(1:k, 1:end-1) = M;
        graphics.Image = surface(ax, gx, gy, zeros(size(gx)), colorData, ...
            'FaceColor', 'flat', 'EdgeColor', 'none');
    end
    colormap(ax, patworks.plot.internal.divergingMap());
    clim(ax, limits);
    xlim(ax, sort(xEdges([1 end])));
    ylim(ax, [0.5 k + 0.5]);
    ax.YDir = 'reverse';
    ax.YTick = 1:k;
    ax.YTickLabel = cellstr(rowLabels);
    ax.TickLabelInterpreter = 'none';
    patworks.plotting.internal.attachDataTips(graphics.Image, {}, XLabel=axisText, ...
        YLabel="Component");

    valueText = kindLabel(options.Kind);
    if options.Normalize == "component"
        valueText = valueText + " / max |" + lower(valueText) + "|";
    end
    graphics.Colorbar = colorbar(ax);
    graphics.Colorbar.Label.String = valueText;
    graphics.Colorbar.Label.Interpreter = 'none';
    graphics.Colorbar.FontSize = S.ColorbarFontSize;
    graphics.Legend = [];

    titleText = options.Title;
    if ismissing(titleText)
        titleText = kindLabel(options.Kind) + "s";
    end
    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        subtitleText = modelText;
        if ~isempty(d)
            subtitleText = subtitleText + "  ·  " + patworks.plot.internal.describeData(d);
        end
        if options.Normalize == "component"
            subtitleText = subtitleText + "  ·  each component scaled to max |value| = 1";
        end
    end
    if ~isempty(prep)
        axisText = axisText + " (preprocessed space)";
    end
    patworks.plot.internal.finish(ax, titleText, subtitleText, axisText, "Component");

    data = table(c.', rowLabels.', M, scale, ...
        'VariableNames', {'Component', 'Label', 'Values', 'Scale'});
    info = struct('Kind', options.Kind, 'Components', c, 'Axis', axisValues, ...
        'Normalize', options.Normalize, 'Matrix', M, 'ColorLimits', limits, ...
        'ExplainedX', xPercent, 'ExplainedY', yPercent, 'Preprocessed', ~isempty(prep));
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end

function text = kindLabel(kind)
    if kind == "weights"
        text = "Weight";
    else
        text = "Loading";
    end
end

function tf = isUniform(values)
    tf = true;
    if numel(values) > 2
        steps = diff(values);
        tf = max(abs(steps - steps(1))) <= 1e-6 * max(abs(steps(1)), eps);
    end
end

function edges = pixelEdges(values)
    % Cell boundaries half-way between neighbouring coordinates.
    if isscalar(values)
        edges = values + [-0.5 0.5];
        return
    end
    middle = (values(1:end-1) + values(2:end)) / 2;
    edges = [values(1) - (values(2) - values(1)) / 2, middle, ...
        values(end) + (values(end) - values(end-1)) / 2];
end
