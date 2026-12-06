function h = coefficients(model, data, options)
    %coefficients - Plot the regression vector along the spectral axis
    %   H = patworks.plot.coefficients(MODEL) answers "what is the
    %   regression vector along the axis?". It draws the coefficients of a
    %   fitted PLS (or any regressor with Coef) with a grey zero line.
    %
    %   For a pipeline the coefficients are those of the final model in
    %   the preprocessed space (after every preprocessing step), and the
    %   y-axis label says so; they apply to preprocessed spectra, not raw.
    %
    %   H = patworks.plot.coefficients(MODEL,D) takes the axis from the
    %   SpectralData D the model was fitted on (routed through the
    %   preprocessing) and the response name and units from D.
    %
    %   Options:
    %       Response - which response, by column or name (default 1)
    %       Exclude  - N-by-2 axis ranges to shade
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per variable (Variable, Axis, Coefficient);
    %   H.Info holds Response, Intercept and Preprocessed.
    %
    %   Example:
    %       d = patworks.datasets.load("tablets");
    %       cal = d.role("calibration");
    %       model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
    %           patworks.regression.PLS(NumComponents=5)}), cal);
    %       patworks.plot.coefficients(model, cal);
    %
    %   See also patworks.plot.importance, patworks.plot.loadings
    arguments
        model
        data = []
        options.Response {patworks.plot.internal.mustBeResponse} = 1
        options.Exclude (:,2) double = zeros(0, 2)
        options.Title (1,1) string = "Regression vector"
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    [modelText, estimator, prep] = patworks.plot.internal.describeModel(model);
    if ~isprop(estimator, 'Coef') || isempty(estimator.Coef)
        error('patworks:plot:NoCoefficients', ...
            'The model (or the last pipeline step) must be a fitted regressor with Coef.');
    end
    p = estimator.NumFeaturesIn;
    B = double(estimator.Coef);
    if size(B, 2) ~= p && size(B, 1) == p
        B = B.';                     % features-by-targets storage
    end
    r = patworks.plot.internal.responseIndex(options.Response, data);
    if r > size(B, 1)
        error('patworks:plot:Response', 'The model has %d responses.', size(B, 1));
    end
    b = B(r, :);
    [axis, axisText, d] = patworks.plot.internal.aModelAxis(estimator, prep, data);

    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "spectral", options.Visible);
    S = patworks.plotting.Style;
    graphics = struct();
    graphics.Excluded = patworks.plot.internal.shadeRegions(ax, options.Exclude);
    graphics.ZeroLine = yline(ax, 0, ':', 'Color', S.ZeroLineColor, 'LineWidth', 1.0, ...
        'HandleVisibility', 'off');
    color = patworks.plot.internal.roleStyle("calibration", 1);
    graphics.Line = plot(ax, axis, b, '-', 'Color', color, 'LineWidth', S.LineWidth);
    patworks.plotting.internal.attachDataTips(graphics.Line, {}, ...
        XLabel=axisText, YLabel="Coefficient");
    ax.XLimitMethod = 'tight';
    graphics.Legend = [];

    responseText = "";
    if ~isempty(d) && d.NumResponses >= r
        responseText = d.ResponseNames(r);
    elseif size(B, 1) > 1
        responseText = "response " + string(r);
    end
    yText = "Coefficient";
    if strlength(responseText) > 0
        yText = yText + " for " + responseText;
    end
    if ~isempty(prep)
        yText = yText + " (preprocessed space)";
    end
    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        subtitleText = modelText;
        if ~isempty(prep)
            subtitleText = subtitleText + "  ·  applies after preprocessing";
        end
        if ~isempty(d)
            subtitleText = subtitleText + "  ·  " + patworks.plot.internal.describeData(d);
        end
    end
    patworks.plot.internal.finish(ax, options.Title, subtitleText, axisText, yText);

    data = table((1:p).', axis(:), b(:), 'VariableNames', {'Variable', 'Axis', 'Coefficient'});
    intercept = NaN;
    if isprop(estimator, 'Intercept') && numel(estimator.Intercept) >= r
        intercept = double(estimator.Intercept(r));
    end
    info = struct('Response', r, 'Intercept', intercept, 'Axis', axis, ...
        'Preprocessed', ~isempty(prep));
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end
