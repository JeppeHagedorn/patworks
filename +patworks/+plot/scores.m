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
    %   calibration scores: the Hotelling T² limit of the two plotted
    %   components for a new sample, 2(n²-1)/(n(n-2))·F(2, n-2), around the
    %   mean and covariance (n-1) of the calibration scores, so it is
    %   rotated when the scores are correlated (RotatedPCA, SparsePCA).
    %   H.Data.OutsideLimit flags samples outside it.
    %
    %   A model with one component is drawn as its score against the sample
    %   index (whatever Components says), with the limit as two coral
    %   lines at ±sqrt(T² limit for one component · var).
    %
    %   Options:
    %       Components - two components to plot (default [1 2])
    %       ColorBy    - response name, Samples column, "role" or vector
    %       Ellipse    - draw the confidence ellipse (default true)
    %       Confidence - ellipse level (default 0.95)
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per sample (SampleID, the two scores, or
    %   SampleIndex and the score for one component, OutsideLimit, and
    %   Color, ColorMissing with ColorBy). H.Info holds Components,
    %   Confidence, T2Limit, EllipseRadii (half-extent of the limit along
    %   each plotted component, sqrt(T2Limit·var)), EllipseCenter,
    %   Covariance and NumOutside.
    %
    %   To explore instead (step through components, click a sample to mark
    %   it in every view, plot any two diagnostics), use
    %   patworks.inspect(MODEL,D).
    %
    %   Example:
    %       d = patworks.datasets.load("tablets"); cal = d.role("calibration");
    %       model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
    %           patworks.decomposition.PCA(NumComponents=4)}), cal);
    %       patworks.plot.scores(model, cal, ColorBy="API");
    %
    %   See also patworks.plot.loadings, patworks.plot.scree, patworks.inspect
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
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    [modelText, estimator] = patworks.plot.internal.describeModel(model);
    if ~isprop(estimator, 'XScores') || isempty(estimator.XScores)
        error('patworks:plot:NoScores', ...
            'The model (or the last pipeline step) must be a fitted latent-variable model with XScores.');
    end
    calibration = double(estimator.XScores);
    c = options.Components;
    numComponents = size(calibration, 2);
    oneComponent = numComponents == 1;
    if oneComponent
        c = 1;
    elseif any(c > numComponents)
        error('patworks:plot:Components', 'The model has %d components.', numComponents);
    end
    if isempty(data)
        T = calibration;
        d = patworks.SpectralData(zeros(size(T, 1), 0));
        dataText = "calibration, n = " + string(size(T, 1));
    else
        d = patworks.plot.internal.asData(data);
        % Raw scores, on the scale of XScores and of the limit (a PCA with
        % Whiten=true would otherwise be compared with an unwhitened ellipse).
        [~, T] = patworks.plot.internal.latentInput(model, estimator, d);
        dataText = patworks.plot.internal.describeData(d);
    end
    T = double(T);
    spec = patworks.plot.internal.colorSpec(d, options.ColorBy);
    labels = componentLabels(estimator, [c, c]);
    if oneComponent
        x = (1:size(T, 1)).';
        y = T(:, 1);
        labels = ["Sample index", labels(1)];
    else
        x = T(:, c(1));
        y = T(:, c(2));
    end

    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "square", options.Visible);
    graphics = struct();
    S = patworks.plotting.Style;
    graphics.ZeroLines = [xline(ax, 0, ':', 'Color', S.ZeroLineColor, 'HandleVisibility', 'off'); ...
        yline(ax, 0, ':', 'Color', S.ZeroLineColor, 'HandleVisibility', 'off')];
    if oneComponent
        delete(graphics.ZeroLines(1));
        graphics.ZeroLines = graphics.ZeroLines(2);
    end
    [graphics.Points, legendLabels, graphics.Colorbar] = patworks.plot.internal.drawPoints( ...
        ax, x, y, spec, d.SampleID, XLabel=labels(1), YLabel=labels(2));

    outside = false(size(T, 1), 1);
    info = struct('Components', c, 'Confidence', options.Confidence, 'T2Limit', NaN, ...
        'EllipseRadii', NaN(1, numel(c)), 'EllipseCenter', NaN(1, numel(c)), ...
        'Covariance', NaN(numel(c)), 'NumOutside', 0);
    graphics.Ellipse = [];
    if options.Ellipse
        n = size(calibration, 1);
        k = numel(c);
        if n - k < 1
            error('patworks:plot:TooFewSamples', ...
                'The confidence limit needs more calibration samples (%d) than components (%d).', n, k);
        end
        limit = k * (n^2 - 1) / (n * (n - k)) * ...
            patworks.outliers.internal.fQuantile(options.Confidence, k, n - k);
        center = mean(calibration(:, c), 1);
        covariance = cov(calibration(:, c));
        coral = patworks.plotting.internal.colorRgb(S.ThresholdColor);
        limitText = sprintf('%g %% limit', 100*options.Confidence);
        if oneComponent
            half = sqrt(limit * covariance);
            graphics.Ellipse = [ ...
                yline(ax, center + half, '--', 'Color', coral, 'LineWidth', 1.2, 'DisplayName', limitText); ...
                yline(ax, center - half, '--', 'Color', coral, 'LineWidth', 1.2, 'HandleVisibility', 'off')];
            outside = abs(T(:, 1) - center) > half;
        else
            [vectors, variances] = eig((covariance + covariance.') / 2, 'vector');
            theta = linspace(0, 2*pi, 241);
            circle = [cos(theta); sin(theta)];
            curve = center.' + vectors * (sqrt(limit * max(variances, 0)) .* circle);
            graphics.Ellipse = plot(ax, curve(1, :), curve(2, :), '--', ...
                'Color', coral, 'LineWidth', 1.2, 'DisplayName', limitText);
            centred = T(:, c) - center;
            outside = sum((centred / covariance) .* centred, 2) > limit;
        end
        info.T2Limit = limit;
        info.EllipseRadii = sqrt(limit * diag(covariance)).';
        info.EllipseCenter = center;
        info.Covariance = covariance;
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

    if oneComponent
        data = table(string(d.SampleID), x, y, outside, ...
            'VariableNames', {'SampleID', 'SampleIndex', char(shortLabel(estimator, 1)), 'OutsideLimit'});
    else
        data = table(string(d.SampleID), x, y, outside, ...
            'VariableNames', {'SampleID', char(shortLabel(estimator, c(1))), ...
            char(shortLabel(estimator, c(2))), 'OutsideLimit'});
    end
    data = patworks.plot.internal.addColorColumns(data, spec);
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
    if contains(class(estimator), ["PCA", "PCR"])
        text = "PC" + string(k);
    else
        text = "LV" + string(k);
    end
end
