function h = scores(model, data, options)
    %scores - Plot sample scores on two latent components
    %   H = patworks.plot.scores(MODEL) plots the calibration scores stored
    %   in a fitted PCA, PLS or pipeline ending in one.
    %
    %   H = patworks.plot.scores(MODEL,D) projects the SpectralData (or
    %   matrix) D through MODEL first, so preprocessing is applied.
    %
    %   Axis labels report explained variance, e.g. "LV1 (31.2 % X, 58.4 % Y)".
    %   A coral ellipse marks the Confidence region (default 95 %) of the
    %   calibration scores; H.Data.OutsideLimit flags samples outside it.
    %
    %   Options:
    %       Components - two components to plot (default [1 2])
    %       ColorBy    - response name, Samples column, "role" or vector
    %       Ellipse    - draw the confidence ellipse (default true)
    %       Confidence - ellipse level (default 0.95)
    %       Title, Subtitle, Parent, Visible
    %
    %   Example:
    %       d = patworks.datasets.load("tablets"); cal = d.role("calibration");
    %       model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
    %           patworks.decomposition.PCA(NumComponents=4)}), cal);
    %       patworks.plot.scores(model, cal, ColorBy="API");
    %
    %   See also patworks.plot.loadings, patworks.plot.scree
    arguments
        model
        data = []
        options.Components (1,2) double {mustBeInteger, mustBePositive} = [1 2]
        options.ColorBy = []
        options.Ellipse (1,1) logical = true
        options.Confidence (1,1) double {mustBeGreaterThan(options.Confidence, 0), ...
            mustBeLessThan(options.Confidence, 1)} = 0.95
        options.Title (1,1) string = "Scores"
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible (1,1) string = "on"
    end
    [modelText, estimator] = patworks.plot.internal.describeModel(model);
    if ~isprop(estimator, 'XScores') || isempty(estimator.XScores)
        error('patworks:plot:NoScores', ...
            'The model (or the last pipeline step) must be a fitted latent-variable model with XScores.');
    end
    calibration = estimator.XScores;
    c = options.Components;
    if any(c > size(calibration, 2))
        error('patworks:plot:Components', 'The model has %d components.', size(calibration, 2));
    end
    if isempty(data)
        T = calibration;
        d = patworks.SpectralData(zeros(size(T, 1), 0));
        dataText = "calibration, n = " + string(size(T, 1));
    else
        d = patworks.plot.internal.asData(data);
        T = transform(model, d);
        if isa(T, 'patworks.SpectralData')
            T = T.X;
        end
        dataText = patworks.plot.internal.describeData(d);
    end
    spec = patworks.plot.internal.colorSpec(d, options.ColorBy);
    labels = componentLabels(estimator, c);

    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "square", options.Visible);
    graphics = struct();
    S = patworks.plotting.Style;
    graphics.ZeroLines = [xline(ax, 0, ':', 'Color', S.ZeroLineColor, 'HandleVisibility', 'off'); ...
        yline(ax, 0, ':', 'Color', S.ZeroLineColor, 'HandleVisibility', 'off')];
    [graphics.Points, legendLabels, graphics.Colorbar] = patworks.plot.internal.drawPoints( ...
        ax, T(:, c(1)), T(:, c(2)), spec, d.SampleID, XLabel=labels(1), YLabel=labels(2));

    outside = false(size(T, 1), 1);
    info = struct('Components', c, 'Confidence', options.Confidence, 'EllipseRadii', [NaN NaN]);
    graphics.Ellipse = [];
    if options.Ellipse
        radii = sqrt(var(calibration(:, c), 0, 1) * ...
            patworks.internal.robust.chi2Quantile(options.Confidence, 2));
        angle = linspace(0, 2*pi, 241);
        coral = patworks.plotting.internal.colorRgb(S.ThresholdColor);
        graphics.Ellipse = plot(ax, radii(1)*cos(angle), radii(2)*sin(angle), '--', ...
            'Color', coral, 'LineWidth', 1.2, ...
            'DisplayName', sprintf('%g %% limit', 100*options.Confidence));
        outside = (T(:, c(1)) / radii(1)).^2 + (T(:, c(2)) / radii(2)).^2 > 1;
        info.EllipseRadii = radii;
        info.NumOutside = nnz(outside);
    end
    graphics.Legend = [];
    if numel(legendLabels) > 1
        graphics.Legend = patworks.plotting.internal.enableInteractiveLegend(ax, ...
            graphics.Points, cellstr(legendLabels), 'Location', 'best');
    end
    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        subtitleText = modelText + "  ·  " + dataText;
    end
    patworks.plot.internal.finish(ax, options.Title, subtitleText, labels(1), labels(2));

    data = table(d.SampleID, T(:, c(1)), T(:, c(2)), outside, ...
        'VariableNames', {'SampleID', char(shortLabel(estimator, c(1))), ...
        char(shortLabel(estimator, c(2))), 'OutsideLimit'});
    if spec.Kind ~= "none"
        data.Color = spec.Values;
    end
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end

function labels = componentLabels(estimator, c)
    labels = strings(1, 2);
    xRatio = ratio(estimator, ["ExplainedXVarianceRatio", "ExplainedVarianceRatio"]);
    yRatio = ratio(estimator, "ExplainedYVarianceRatio");
    for k = 1:2
        text = shortLabel(estimator, c(k));
        if ~isempty(xRatio) && numel(xRatio) >= c(k)
            if ~isempty(yRatio) && numel(yRatio) >= c(k)
                text = text + sprintf(' (%.1f %% X, %.1f %% Y)', xRatio(c(k)), yRatio(c(k)));
            else
                text = text + sprintf(' (%.1f %%)', xRatio(c(k)));
            end
        end
        labels(k) = text;
    end
end

function value = ratio(estimator, names)
    value = [];
    for name = names
        if isprop(estimator, name) && ~isempty(estimator.(name))
            value = 100 * double(estimator.(name)(:)).';
            if any(value > 100.5)
                value = value / 100;   % already in percent
            end
            return
        end
    end
end

function text = shortLabel(estimator, k)
    if contains(class(estimator), "PCA")
        text = "PC" + string(k);
    else
        text = "LV" + string(k);
    end
end
