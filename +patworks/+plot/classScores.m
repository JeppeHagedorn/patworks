function h = classScores(model, data, options)
    %classScores - Plot each sample's distance to two classes (Coomans plot)
    %   H = patworks.plot.classScores(MODEL,D) answers "does each sample
    %   belong to class A, class B, both or neither?".
    %
    %   For SIMCA the axes are the reduced distances of every sample in D
    %   to the two class models, as used by MODEL.Rule ("both": the larger
    %   of Q/Qlim and T²/T²lim; "q": Q/Qlim; "t2": T²/T²lim; "combined":
    %   sqrt((Q/Qlim)² + (T²/T²lim)²)/sqrt(2)). A sample is accepted by a
    %   class when its distance is at most 1, so the two class limits are
    %   the coral dashed lines at 1: the lower-left box is "both", the
    %   upper-right region "neither".
    %
    %   For PLS-DA the axes are the Euclidean distances, in latent-variable
    %   score space, to the two class centroids that PLSDA classifies by; the
    %   grey dotted 1:1 line is the boundary between the two classes.
    %
    %   Points are coloured by the true class (D.classLabels(): Samples.Class
    %   or the ClassColumn) when known.
    %   MODEL may be a pipeline ending in SIMCA or PLSDA.
    %
    %   The default subtitle gives the confidence level of the SIMCA limits.
    %
    %   Options:
    %       Classes - the two classes to compare (default the first two)
    %       Truth   - true labels instead of D's class labels
    %       LogScale - "auto" (default: log axes when distances exceed 20),
    %                 "none" (linear axes) or "all" (log axes)
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per sample (SampleID, Class, DistanceA,
    %   DistanceB, plus InA/InB for SIMCA); H.Info holds the classes, the
    %   limits and, for SIMCA, how many samples fall in each region. The
    %   axis limits (H.Info.AxisLimits) cover every finite distance and the
    %   class limits; a sample with an infinite distance is drawn on the
    %   upper edge (H.Info.Plotted holds the drawn coordinates,
    %   H.Info.NumOffScale counts such samples), so no sample is hidden.
    %
    %   Example:
    %       d = patworks.datasets.load("iris");
    %       model = fit(patworks.classification.SIMCA(NumComponents=2), d);
    %       patworks.plot.classScores(model, d, Classes=["versicolor" "virginica"]);
    %
    %   See also patworks.classification.SIMCA, patworks.classification.PLSDA,
    %       patworks.plot.confusion
    arguments
        model
        data
        options.Classes (1,:) string = strings(1, 0)
        options.Truth = []
        options.LogScale (1,1) string {mustBeMember(options.LogScale, ["auto","none","all"])} = "auto"
        options.Title (1,1) string = "Class distances"
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    d = patworks.plot.internal.asData(data);
    c = patworks.plot.internal.coomansData(model, d, options.Classes, options.Truth, options.LogScale);
    [kind, estimator, modelText, truth, hasTruth, names] = deal(c.Kind, c.Estimator, c.ModelText, ...
        c.Truth, c.HasTruth, c.Classes);
    [distances, inside, axisText, limits, plotted, offScale] = deal(c.Distances, c.Inside, ...
        c.AxisText, c.AxisLimits, c.Plotted, c.OffScale);

    spec = patworks.plot.internal.colorSpec(d, []);
    if hasTruth
        spec = patworks.plot.internal.colorSpec(d, truth);
        spec.Label = "Class";
    end
    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "square", options.Visible);
    S = patworks.plotting.Style;
    graphics = struct('Limits', [], 'Boundary', []);
    if c.Scale == "log"
        set(ax, 'XScale', 'log', 'YScale', 'log');
    end
    if kind == "SIMCA"
        coral = patworks.plotting.internal.colorRgb(S.ThresholdColor);
        graphics.Limits = [ ...
            xline(ax, 1, '--', 'Color', coral, 'LineWidth', 1.2, 'DisplayName', names(1) + " limit"); ...
            yline(ax, 1, '--', 'Color', coral, 'LineWidth', 1.2, 'DisplayName', names(2) + " limit")];
    else
        graphics.Boundary = plot(ax, limits, limits, ':', 'Color', S.ReferenceColor, ...
            'LineWidth', 1.0, 'HandleVisibility', 'off');
    end
    [graphics.Points, legendLabels, graphics.Colorbar] = patworks.plot.internal.drawPoints( ...
        ax, plotted(:, 1), plotted(:, 2), spec, d.SampleID, XLabel=axisText(1), YLabel=axisText(2));
    xlim(ax, limits); ylim(ax, limits);
    if c.Scale == "log"
        % Every decade gets its number (MATLAB may label only 10^0).
        decades = ceil(log10(limits(1))):floor(log10(limits(2)));
        decades = decades(mod(decades, ceil(numel(decades) / 8)) == 0);
        if numel(decades) > 1
            xticks(ax, 10.^decades);
            yticks(ax, 10.^decades);
        end
    end

    graphics.Legend = [];
    legendHandles = graphics.Points(:);
    if spec.Kind ~= "categorical"
        legendHandles = gobjects(0, 1);
        legendLabels = strings(0, 1);
    end
    if kind == "SIMCA"
        legendHandles = [legendHandles; graphics.Limits];
        legendLabels = [legendLabels; names(:) + " limit"];
    end
    if numel(legendHandles) > 1
        % Outside the axes: samples far from both classes sit in the upper
        % right corner, where a legend inside would hide them.
        graphics.Legend = patworks.plotting.internal.enableInteractiveLegend(ax, ...
            legendHandles, cellstr(legendLabels), 'Location', 'northeastoutside');
    end

    info = struct('Kind', kind, 'Classes', names, 'Rule', "", 'Confidence', NaN, ...
        'Limits', [NaN NaN], 'Scale', string(ax.XScale), 'AxisLimits', limits, ...
        'Plotted', plotted, 'NumOffScale', nnz(any(offScale, 2)));
    data = table(d.SampleID, truth, distances(:, 1), distances(:, 2), ...
        'VariableNames', {'SampleID','Class','DistanceA','DistanceB'});
    if kind == "SIMCA"
        data.InA = inside(:, 1);
        data.InB = inside(:, 2);
        info.Rule = string(estimator.Rule);
        info.Confidence = estimator.Confidence;
        info.Limits = [1 1];
        info.NumOnlyA = nnz(inside(:, 1) & ~inside(:, 2));
        info.NumOnlyB = nnz(~inside(:, 1) & inside(:, 2));
        info.NumBoth = nnz(all(inside, 2));
        info.NumNeither = nnz(~any(inside, 2));
        % Short lines, clear of the class limits; the card keeps four at most.
        card = [sprintf("Only %s %d", names(1), info.NumOnlyA); ...
            sprintf("Only %s %d", names(2), info.NumOnlyB); ...
            sprintf("Both %d  ·  neither %d", info.NumBoth, info.NumNeither)];
        limitText = sprintf("%g %% limits", 100 * estimator.Confidence);
    else
        nearerA = distances(:, 1) < distances(:, 2);
        info.NumNearerA = nnz(nearerA);
        info.NumNearerB = nnz(~nearerA);
        card = [sprintf("Nearer %s %d", names(1), info.NumNearerA); ...
            sprintf("Nearer %s %d", names(2), info.NumNearerB)];
        limitText = strings(1, 0);
    end
    if info.NumOffScale > 0
        card(end+1, 1) = sprintf("%d off scale (on the edge)", info.NumOffScale);
    end
    graphics.Metrics = patworks.plot.internal.card(ax, card);

    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        subtitleText = strjoin([modelText, patworks.plot.internal.describeData(d), limitText], "  ·  ");
    end
    patworks.plot.internal.finish(ax, options.Title, subtitleText, axisText(1), axisText(2));
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end
