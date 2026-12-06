function h = scree(model, options)
    %scree - Plot explained variance per component with its cumulative sum
    %   H = patworks.plot.scree(MODEL) answers "how much X (and Y) variance
    %   does each component explain?". Bars show the variance explained by
    %   each component of a fitted PCA, PLS or pipeline ending in one; lines
    %   with markers show the cumulative percentage. PLS shows X and Y side
    %   by side. A one-component model shows one bar (pair) and one point.
    %
    %   Options:
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per bar (Block "X" or "Y", Component,
    %   Explained, Cumulative, all in %); H.Info holds ExplainedX,
    %   ExplainedY, CumulativeX and CumulativeY.
    %
    %   Example:
    %       d = patworks.datasets.load("tablets");
    %       model = fit(patworks.regression.PLS(NumComponents=8), d.role("calibration"));
    %       patworks.plot.scree(model);
    %
    %   See also patworks.plot.loadings, patworks.plot.cvCurve
    arguments
        model
        options.Title (1,1) string = "Explained variance"
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    [modelText, estimator] = patworks.plot.internal.describeModel(model);
    [xPercent, yPercent, prefix] = patworks.plot.internal.aExplained(estimator);
    if isempty(xPercent)
        error('patworks:plot:NoExplainedVariance', ...
            'The model (or the last pipeline step) does not report explained variance.');
    end
    A = numel(xPercent);
    hasY = numel(yPercent) == A;
    components = (1:A).';

    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "wide", options.Visible);
    S = patworks.plotting.Style;
    tab = patworks.plotting.internal.colorMap('tab10');
    graphics = struct();
    cumulativeX = cumsum(xPercent(:));
    if hasY
        cumulativeY = cumsum(yPercent(:));
        if A == 1
            % bar(1, [x y]) would read [x y] as two bars at one x: draw the pair explicitly.
            offsets = [0.82, 1.18];
            graphics.Bars = [bar(ax, offsets(1), xPercent, 0.3, 'EdgeColor', 'none'); ...
                bar(ax, offsets(2), yPercent, 0.3, 'EdgeColor', 'none')];
        else
            graphics.Bars = bar(ax, components, [xPercent(:), yPercent(:)], 'grouped', ...
                'EdgeColor', 'none');
        end
        graphics.Bars(1).FaceColor = tab(1, :);
        graphics.Bars(2).FaceColor = tab(2, :);
        graphics.Bars(1).DisplayName = "X per component";
        graphics.Bars(2).DisplayName = "Y per component";
        if A > 1
            offsets = [graphics.Bars(1).XEndPoints(:), graphics.Bars(2).XEndPoints(:)];
        end
        graphics.Cumulative = [ ...
            plot(ax, offsets(:, 1), cumulativeX, '-o', 'Color', tab(1, :), ...
                'MarkerFaceColor', tab(1, :), 'MarkerEdgeColor', [1 1 1], ...
                'LineWidth', S.LineWidth, 'DisplayName', "X cumulative"); ...
            plot(ax, offsets(:, 2), cumulativeY, '-s', 'Color', tab(2, :), ...
                'MarkerFaceColor', tab(2, :), 'MarkerEdgeColor', [1 1 1], ...
                'LineWidth', S.LineWidth, 'DisplayName', "Y cumulative")];
        series = [graphics.Bars(:); graphics.Cumulative];
        names = ["X per component"; "Y per component"; "X cumulative"; "Y cumulative"];
    else
        cumulativeY = [];
        graphics.Bars = bar(ax, components, xPercent(:), 'FaceColor', tab(1, :), ...
            'EdgeColor', 'none', 'DisplayName', "Per component");
        graphics.Cumulative = plot(ax, components, cumulativeX, '-o', 'Color', tab(1, :) * 0.7, ...
            'MarkerFaceColor', tab(1, :) * 0.7, 'MarkerEdgeColor', [1 1 1], ...
            'LineWidth', S.LineWidth, 'DisplayName', "Cumulative");
        series = [graphics.Bars; graphics.Cumulative];
        names = ["Per component"; "Cumulative"];
    end
    xlim(ax, [0.4, A + 0.6]);
    ylim(ax, [0, max(100, max([cumulativeX; cumulativeY])) * 1.05]);
    if A <= 25
        xticks(ax, components);
    end
    graphics.Legend = patworks.plotting.internal.enableInteractiveLegend(ax, ...
        series, cellstr(names), 'Location', 'east');

    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        subtitleText = modelText;
    end
    xText = "Latent variable (LV)";
    if prefix == "PC"
        xText = "Principal component (PC)";
    end
    patworks.plot.internal.finish(ax, options.Title, subtitleText, xText, "Explained variance (%)");

    block = repmat("X", A, 1);
    data = table(block, components, xPercent(:), cumulativeX, ...
        'VariableNames', {'Block', 'Component', 'Explained', 'Cumulative'});
    if hasY
        data = [data; table(repmat("Y", A, 1), components, yPercent(:), cumulativeY, ...
            'VariableNames', {'Block', 'Component', 'Explained', 'Cumulative'})];
    end
    info = struct('ExplainedX', xPercent(:).', 'ExplainedY', reshape(yPercent, 1, []), ...
        'CumulativeX', cumulativeX.', 'CumulativeY', reshape(cumulativeY, 1, []), ...
        'NumComponents', A);
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end
