function h = loadings(model, data, options)
    %loadings - Plot component loadings (or weights) along the spectral axis
    %   H = patworks.plot.loadings(MODEL) answers "what does each component
    %   look like spectrally?". It draws the X loadings of a fitted PCA,
    %   PLS or pipeline ending in one, one line per component, with the
    %   explained variance in the legend.
    %
    %   H = patworks.plot.loadings(MODEL,D) takes the axis from the
    %   SpectralData D the model was fitted on (routed through the
    %   pipeline's preprocessing, so selected ranges keep their
    %   coordinates). Without D the axis comes from the model's fitted
    %   feature schema when it has one, else 1..p.
    %
    %   Options:
    %       Kind       - "loadings" (default; PCA components, PLS
    %                    XLoadings) or "weights" (PLS XWeights)
    %       Components - components to draw (default first min(3,A))
    %       Exclude    - N-by-2 axis ranges to shade
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per component (Component, Label, Values: the
    %   drawn 1-by-p vector); H.Info holds Kind, Components, Axis and the
    %   explained X (and Y) variance in percent.
    %
    %   Example:
    %       d = patworks.datasets.load("tablets");
    %       cal = d.role("calibration");
    %       model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
    %           patworks.decomposition.PCA(NumComponents=4)}), cal);
    %       patworks.plot.loadings(model, cal, Components=1:2);
    %
    %   See also patworks.plot.scores, patworks.plot.scree, patworks.plot.coefficients
    arguments
        model
        data = []
        options.Kind (1,1) string {mustBeMember(options.Kind, ["loadings","weights"])} = "loadings"
        options.Components double {mustBeInteger, mustBePositive} = []
        options.Exclude (:,2) double = zeros(0, 2)
        options.Title (1,1) string = missing
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    [modelText, estimator, prep] = patworks.plot.internal.describeModel(model);
    P = loadingMatrix(estimator, options.Kind);
    A = size(P, 2);
    c = reshape(options.Components, 1, []);
    if isempty(c)
        c = 1:min(3, A);
    end
    if any(c > A)
        error('patworks:plot:Components', 'The model has %d components.', A);
    end
    [axis, axisText, d] = patworks.plot.internal.aModelAxis(estimator, prep, data);
    [xPercent, yPercent, prefix, labels] = patworks.plot.internal.aExplained(estimator, c);

    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "spectral", options.Visible);
    S = patworks.plotting.Style;
    graphics = struct();
    graphics.Excluded = patworks.plot.internal.shadeRegions(ax, options.Exclude);
    graphics.ZeroLine = yline(ax, 0, ':', 'Color', S.ZeroLineColor, 'LineWidth', 1.0, ...
        'HandleVisibility', 'off');
    graphics.Lines = gobjects(numel(c), 1);
    for k = 1:numel(c)
        graphics.Lines(k) = plot(ax, axis, P(:, c(k)).', '-', ...
            'Color', patworks.plot.internal.roleStyle("component", c(k)), 'LineWidth', S.LineWidth, ...
            'DisplayName', labels(k));
        patworks.plotting.internal.attachDataTips(graphics.Lines(k), ...
            {'Component', repmat(prefix + string(c(k)), numel(axis), 1)}, ...
            XLabel=axisText, YLabel=kindLabel(options.Kind));
    end
    ax.XLimitMethod = 'tight';
    graphics.Legend = [];
    if numel(c) > 1
        graphics.Legend = patworks.plotting.internal.enableInteractiveLegend(ax, ...
            graphics.Lines, cellstr(labels), 'Location', 'best');
    end

    titleText = options.Title;
    if ismissing(titleText)
        titleText = "Loadings";
        if options.Kind == "weights"
            titleText = "Weights";
        end
    end
    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        subtitleText = modelText;
        if ~isempty(d)
            subtitleText = subtitleText + "  ·  " + patworks.plot.internal.describeData(d);
        end
    end
    yText = kindLabel(options.Kind);
    if ~isempty(prep)
        yText = yText + " (preprocessed space)";
    end
    patworks.plot.internal.finish(ax, titleText, subtitleText, axisText, yText);

    explainedX = NaN(numel(c), 1);
    explainedY = NaN(numel(c), 1);
    if numel(xPercent) >= max(c), explainedX = reshape(xPercent(c), [], 1); end
    if numel(yPercent) >= max(c), explainedY = reshape(yPercent(c), [], 1); end
    data = table(c.', labels.', P(:, c).', explainedX, explainedY, ...
        'VariableNames', {'Component', 'Label', 'Values', 'ExplainedX', 'ExplainedY'});
    info = struct('Kind', options.Kind, 'Components', c, 'Axis', axis, ...
        'ExplainedX', xPercent, 'ExplainedY', yPercent, 'Preprocessed', ~isempty(prep));
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end

function P = loadingMatrix(estimator, kind)
    if ~isprop(estimator, 'IsFitted') || ~estimator.IsFitted
        error('patworks:plot:NotFitted', 'Fit the model first and keep the returned value.');
    end
    p = estimator.NumFeaturesIn;
    if kind == "weights"
        if ~isprop(estimator, 'XWeights') || isempty(estimator.XWeights)
            error('patworks:plot:NoWeights', ...
                'Weights exist for PLS-type models only; use Kind="loadings".');
        end
        P = double(estimator.XWeights);
    elseif isprop(estimator, 'XLoadings')
        P = double(estimator.XLoadings);
    elseif isprop(estimator, 'Components')
        P = double(estimator.Components).';
    else
        error('patworks:plot:NoLoadings', ...
            'The model (or the last pipeline step) must be a fitted PCA or PLS-type model.');
    end
    if size(P, 1) ~= p && size(P, 2) == p
        P = P.';
    end
    if size(P, 1) ~= p
        error('patworks:plot:NoLoadings', 'The loadings do not match the %d model variables.', p);
    end
end

function text = kindLabel(kind)
    if kind == "weights"
        text = "Weight";
    else
        text = "Loading";
    end
end
