function h = importance(model, data, options)
    %importance - Plot VIP scores or selectivity ratios along the spectral axis
    %   H = patworks.plot.importance(MODEL) answers "which variables does
    %   the PLS model rely on?". It draws the Variable Importance in
    %   Projection (VIP) of a fitted PLS (or pipeline ending in one) with a
    %   coral dashed threshold at 1 (the usual "greater than average" rule).
    %   VIP is computed by patworks.featureSelection.VIPSelector.
    %
    %   H = patworks.plot.importance(MODEL,D,Method="sr") draws the
    %   selectivity ratio, computed by patworks.featureSelection.SRSelector
    %   on D routed through the pipeline's fitted preprocessing (the data
    %   the final PLS sees). SR needs D; pass the calibration data.
    %
    %   D also supplies the axis (and its units) in either case.
    %
    %   Options:
    %       Method    - "vip" (default) or "sr"
    %       Threshold - threshold line (default 1 for VIP, none for SR);
    %                   NaN hides it
    %       Exclude   - N-by-2 axis ranges to shade
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per variable (Variable, Axis, Value, Above);
    %   H.Info holds Method, Threshold and NumAbove.
    %
    %   Example:
    %       d = patworks.datasets.load("tablets");
    %       cal = d.role("calibration");
    %       model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
    %           patworks.regression.PLS(NumComponents=5)}), cal);
    %       patworks.plot.importance(model, cal);
    %       patworks.plot.importance(model, cal, Method="sr");
    %
    %   See also patworks.featureSelection.VIPSelector,
    %       patworks.featureSelection.SRSelector, patworks.plot.coefficients
    arguments
        model
        data = []
        options.Method (1,1) string {mustBeMember(options.Method, ["vip","sr"])} = "vip"
        options.Threshold double {mustBeScalarOrEmpty} = []
        options.Exclude (:,2) double = zeros(0, 2)
        options.Title (1,1) string = missing
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    [modelText, estimator, prep] = patworks.plot.internal.describeModel(model);
    p = estimator.NumFeaturesIn;
    [axis, axisText, d] = patworks.plot.internal.aModelAxis(estimator, prep, data);
    if options.Method == "vip"
        selector = patworks.featureSelection.VIPSelector(estimator).fit(zeros(1, p));
        name = "VIP";
        titleText = "Variable importance (VIP)";
        threshold = 1;
    else
        if isempty(d)
            error('patworks:plot:NeedsData', ...
                'The selectivity ratio needs the calibration data: importance(model, D, Method="sr").');
        end
        X = d.X;
        flat = patworks.internal.unnestModel(model);
        if isa(flat, 'patworks.Pipeline') && numel(flat.Steps) > 1
            X = flat.transformThrough(d, numel(flat.Steps) - 1);
        end
        selector = patworks.featureSelection.SRSelector(estimator).fit(X);
        name = "Selectivity ratio";
        titleText = "Selectivity ratio";
        threshold = NaN;
    end
    if ~isempty(options.Threshold)
        threshold = options.Threshold;
    end
    values = double(selector.FeatureScores);

    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "spectral", options.Visible);
    S = patworks.plotting.Style;
    graphics = struct();
    graphics.Excluded = patworks.plot.internal.shadeRegions(ax, options.Exclude);
    color = patworks.plot.internal.roleStyle("calibration", 1);
    graphics.Line = plot(ax, axis, values, '-', 'Color', color, 'LineWidth', S.LineWidth, ...
        'DisplayName', name);
    patworks.plotting.internal.attachDataTips(graphics.Line, {}, XLabel=axisText, YLabel=name);
    graphics.Threshold = [];
    if isfinite(threshold)
        coral = patworks.plotting.internal.colorRgb(S.ThresholdColor);
        graphics.Threshold = yline(ax, threshold, '--', 'Color', coral, 'LineWidth', 1.2, ...
            'DisplayName', "Threshold " + patworks.plot.internal.formatValue(threshold));
    end
    ax.XLimitMethod = 'tight';
    top = max([values(:); eps]);
    if isfinite(threshold)
        top = max(top, threshold);
    end
    ylim(ax, [0, 1.08 * top]);
    graphics.Legend = [];

    if ~ismissing(options.Title)
        titleText = options.Title;
    end
    above = values > threshold;
    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        subtitleText = modelText;
        if ~isempty(d)
            subtitleText = subtitleText + "  ·  " + patworks.plot.internal.describeData(d);
        end
        if isfinite(threshold)
            subtitleText = subtitleText + sprintf("  ·  %d of %d above %s", nnz(above), p, ...
                patworks.plot.internal.formatValue(threshold));
        end
    end
    yText = name;
    if ~isempty(prep)
        yText = yText + " (preprocessed space)";
    end
    patworks.plot.internal.finish(ax, titleText, subtitleText, axisText, yText);

    data = table((1:p).', axis(:), values(:), above(:), ...
        'VariableNames', {'Variable', 'Axis', 'Value', 'Above'});
    info = struct('Method', options.Method, 'Threshold', threshold, ...
        'NumAbove', nnz(above), 'Axis', axis, 'Preprocessed', ~isempty(prep));
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end
