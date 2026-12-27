function h = multiwayLoadings(model, options)
    %multiwayLoadings - Plot the loadings of one mode of a PARAFAC or Tucker model
    %   H = patworks.plot.multiwayLoadings(MODEL,Mode=K) answers "what does
    %   each component look like in mode K?" (for fluorescence EEM data:
    %   the emission or excitation spectrum of each fitted fluorophore).
    %   MODEL is a fitted patworks.multiway.PARAFAC or Tucker. One line per
    %   component is drawn along the mode in the tab10 colours without coral
    %   (reserved for limits), with a grey dotted zero line. One figure per
    %   call: plot each mode separately.
    %
    %   For the sample mode the factor holds the sample scores, drawn
    %   against the sample index with markers.
    %
    %   Options:
    %       Mode       - mode to plot (default the first non-sample mode)
    %       Axis       - coordinates along the mode (default 1:size)
    %       AxisLabel  - axis label with units, e.g. "Emission (nm)"
    %                    (default "Mode K index")
    %       Components - components to draw (default all)
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per component (Component, Loadings);
    %   H.Info holds the mode, its size and the model type.
    %
    %   Example:
    %       s = patworks.datasets.loadStudy("dorrit");
    %       model = patworks.multiway.PARAFAC(NumComponents=4, ...
    %           SampleMode=s.SampleMode).fit(s.Tensor);
    %       modes = setdiff(1:3, s.SampleMode);
    %       patworks.plot.multiwayLoadings(model, Mode=modes(1), ...
    %           Axis=s.Axes{modes(1)}, AxisLabel="Wavelength (nm)");
    %
    %   See also patworks.multiway.PARAFAC, patworks.multiway.Tucker,
    %       patworks.plot.loadings
    arguments
        model
        options.Mode double {mustBeScalarOrEmpty, mustBeInteger, mustBePositive} = []
        options.Axis = []
        options.AxisLabel (1,1) string = missing
        options.Components double {mustBeInteger, mustBePositive} = []
        options.Title (1,1) string = missing
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    if ~(isa(model, 'patworks.multiway.PARAFAC') || isa(model, 'patworks.multiway.Tucker'))
        error('patworks:plot:MultiwayModel', 'Supply a fitted patworks.multiway.PARAFAC or Tucker model.');
    end
    if ~model.IsFitted || isempty(model.Factors)
        error('patworks:plot:MultiwayModel', 'Fit the model before plotting its loadings.');
    end
    count = numel(model.Factors);
    sampleMode = model.SampleMode;
    whichMode = options.Mode;
    if isempty(whichMode)
        others = setdiff(1:count, sampleMode, 'stable');
        whichMode = others(1);
    end
    if whichMode > count
        error('patworks:plot:Mode', 'The model has %d modes.', count);
    end
    F = model.Factors{whichMode};
    [m, r] = size(F);
    components = options.Components;
    if isempty(components)
        components = 1:r;
    end
    if any(components > r)
        error('patworks:plot:Components', 'Mode %d has %d components.', whichMode, r);
    end
    components = reshape(components, 1, []);
    x = options.Axis;
    if isempty(x)
        x = 1:m;
    end
    x = reshape(double(x), 1, []);
    if numel(x) ~= m
        error('patworks:plot:Axis', 'Axis needs one value per element of mode %d (%d).', whichMode, m);
    end
    isSample = whichMode == sampleMode;
    xText = options.AxisLabel;
    if ismissing(xText)
        if isSample
            xText = "Sample";
        else
            xText = sprintf("Mode %d index", whichMode);
        end
    end
    pieces = split(string(class(model)), ".");
    kind = pieces(end);

    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "spectral", options.Visible);
    S = patworks.plotting.Style;
    graphics = struct();
    graphics.Zero = yline(ax, 0, ':', 'Color', S.ZeroLineColor, 'HandleVisibility', 'off');
    graphics.Lines = gobjects(numel(components), 1);
    style = '-';
    if isSample
        style = '-o';
    end
    for k = 1:numel(components)
        c = components(k);
        color = patworks.plot.internal.roleStyle("component", k);   % never coral (limits)
        graphics.Lines(k) = plot(ax, x, F(:, c).', style, 'Color', color, 'LineWidth', 1.5, ...
            'MarkerSize', 4, 'MarkerFaceColor', color, 'DisplayName', sprintf('Component %d', c));
        patworks.plotting.internal.attachDataTips(graphics.Lines(k), {}, XLabel=xText, ...
            YLabel=sprintf("Component %d", c));
    end
    ax.XLimitMethod = 'tight';
    graphics.Legend = [];
    if numel(components) > 1
        graphics.Legend = patworks.plotting.internal.enableInteractiveLegend(ax, graphics.Lines, ...
            cellstr("Component " + string(components)), ...
            'Location', patworks.plotting.internal.chooseCorner(ax));
    end

    titleText = options.Title;
    if ismissing(titleText)
        if isSample
            titleText = sprintf("Scores (mode %d)", whichMode);
        else
            titleText = sprintf("Loadings (mode %d)", whichMode);
        end
    end
    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        sizes = strjoin(string(model.ModeSizes), " × ");
        if kind == "Tucker"
            rankText = "ranks " + strjoin(string(model.Ranks), ", ");
        else
            rankText = sprintf("%d components", model.NumComponents);
        end
        subtitleText = kind + "  ·  " + rankText + "  ·  " + sizes + " tensor, samples in mode " + ...
            string(sampleMode);
    end
    yText = "Loading";
    if isSample
        yText = "Score";
    end
    patworks.plot.internal.finish(ax, titleText, subtitleText, xText, yText);

    data = table(components(:), F(:, components).', 'VariableNames', {'Component', 'Loadings'});
    info = struct('Mode', whichMode, 'ModeSize', m, 'NumComponents', r, 'SampleMode', sampleMode, ...
        'ModelType', kind, 'Axis', x);
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end
