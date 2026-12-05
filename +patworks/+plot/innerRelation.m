function h = innerRelation(model, data, options)
    %innerRelation - Plot X scores against Y scores for one PLS component
    %   H = patworks.plot.innerRelation(MODEL,D) answers "is the relation
    %   between X and Y along this latent variable linear and free of
    %   outliers?". It draws the X score t against the observed-response
    %   score u of every sample of D for one component of a fitted PLS (or
    %   pipeline ending in one), with the inner regression line fitted to
    %   the drawn scores (least squares with intercept). Scores come from
    %   patworks.inspector.plsInnerRelations (deflated response scores).
    %   Samples without a reference value (NaN) are left out.
    %
    %   Options:
    %       Component - which LV (default 1)
    %       ColorBy   - response name, Samples column, "role" or vector
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per sample (SampleID, XScore, YScore);
    %   H.Info holds Component, Slope, Intercept, R2 (of the drawn line)
    %   and ScoreDefinition.
    %
    %   Example:
    %       d = patworks.datasets.load("tablets");
    %       cal = d.role("calibration");
    %       model = fit(patworks.regression.PLS(NumComponents=5), cal);
    %       patworks.plot.innerRelation(model, cal, Component=2);
    %
    %   See also patworks.inspector.plsInnerRelations, patworks.plot.scores
    arguments
        model
        data
        options.Component (1,1) double {mustBeInteger, mustBePositive} = 1
        options.ColorBy = []
        options.Title (1,1) string = "Inner relation"
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible (1,1) string = "on"
    end
    modelText = patworks.plot.internal.describeModel(model);
    d = patworks.plot.internal.asData(data);
    if d.NumResponses == 0
        error('patworks:plot:NoReference', 'The data need reference values (Y) for Y scores.');
    end
    keep = all(isfinite(d.Y), 2);
    if nnz(keep) < 2
        error('patworks:plot:TooFewSamples', 'At least two samples need reference values.');
    end
    if ~all(keep)
        d = d.rows(keep);
    end
    c = options.Component;
    relation = patworks.inspector.plsInnerRelations(model, d.X, d.Y, Components=c, ...
        Metadata=d.metadata());
    t = double(relation.XScores(:, 1));
    u = double(relation.YScores(:, 1));
    if ~relation.ValidComponents(1) || any(~isfinite(u))
        error('patworks:plot:InvalidComponent', 'Component %d has no defined response score: %s', ...
            c, relation.InvalidReasons(1));
    end
    coefficients = [t, ones(size(t))] \ u;
    slope = coefficients(1);
    intercept = coefficients(2);
    fitted = slope * t + intercept;
    r2 = 1 - sum((u - fitted).^2) / max(sum((u - mean(u)).^2), realmin);

    spec = patworks.plot.internal.colorSpec(d, options.ColorBy);
    xText = sprintf("t%d (X score, LV%d)", c, c);
    yText = sprintf("u%d (Y score, LV%d)", c, c);
    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "square", options.Visible);
    S = patworks.plotting.Style;
    graphics = struct();
    graphics.ZeroLines = [xline(ax, 0, ':', 'Color', S.ZeroLineColor, 'HandleVisibility', 'off'); ...
        yline(ax, 0, ':', 'Color', S.ZeroLineColor, 'HandleVisibility', 'off')];
    span = [min(t), max(t)];
    span = span + [-0.05 0.05] * max(diff(span), eps);
    graphics.Fit = plot(ax, span, slope * span + intercept, '-', ...
        'Color', patworks.plotting.internal.colorRgb(S.ReferenceColor), 'LineWidth', 1.2, ...
        'DisplayName', "Inner regression");
    [graphics.Points, legendLabels, graphics.Colorbar] = patworks.plot.internal.drawPoints( ...
        ax, t, u, spec, d.SampleID, XLabel=xText, YLabel=yText);
    graphics.Legend = [];
    if numel(legendLabels) > 1
        graphics.Legend = patworks.plotting.internal.enableInteractiveLegend(ax, ...
            graphics.Points, cellstr(legendLabels), 'Location', 'northwest');
    end
    card = "Slope " + patworks.plot.internal.formatValue(slope) + "  ·  R² " + ...
        patworks.plot.internal.formatValue(r2);
    graphics.Metrics = patworks.plotting.internal.metricsBox(ax, card, Location="southeast");

    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        subtitleText = modelText + "  ·  " + patworks.plot.internal.describeData(d);
    end
    patworks.plot.internal.finish(ax, options.Title, subtitleText, xText, yText);

    data = table(d.SampleID, t, u, 'VariableNames', {'SampleID', 'XScore', 'YScore'});
    if spec.Kind ~= "none"
        data.Color = spec.Values;
    end
    info = struct('Component', c, 'Slope', slope, 'Intercept', intercept, 'R2', r2, ...
        'ScoreDefinition', relation.ScoreDefinition, 'NumSamples', numel(t));
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end
