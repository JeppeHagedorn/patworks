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
    [estimator, Xp, modelText, truth] = patworks.plot.internal.cClassifierInput(model, d, options.Truth);
    classes = reshape(string(estimator.Classes), 1, []);
    if isempty(options.Classes)
        if numel(classes) < 2
            error('patworks:plot:Classes', 'The model has fewer than two classes.');
        end
        pair = [1 2];
    else
        if numel(options.Classes) ~= 2
            error('patworks:plot:Classes', 'Name exactly two classes.');
        end
        [found, pair] = ismember(options.Classes, classes);
        if ~all(found)
            error('patworks:plot:Classes', 'Classes must be among the model classes (%s).', ...
                strjoin(classes, ", "));
        end
    end
    names = classes(pair);

    hasTruth = ~isempty(truth);
    if ~hasTruth
        truth = strings(d.NumSamples, 1);
    end

    if isa(estimator, 'patworks.classification.SIMCA')
        kind = "SIMCA";
        diagnostics = estimator.diagnostics(Xp);
        distances = zeros(d.NumSamples, 2);
        for k = 1:2
            rq = diagnostics.ReducedQ(:, pair(k));
            rt = diagnostics.ReducedT2(:, pair(k));
            switch string(estimator.Rule)
                case "q"
                    distances(:, k) = rq;
                case "t2"
                    distances(:, k) = rt;
                case "combined"
                    distances(:, k) = hypot(rq, rt) / sqrt(2);
                otherwise
                    distances(:, k) = max(rq, rt);
            end
        end
        inside = diagnostics.Membership(:, pair);
        axisText = "Reduced distance to " + names;
    elseif isa(estimator, 'patworks.classification.PLSDA')
        kind = "PLSDA";
        T = estimator.transform(Xp);
        centroids = estimator.Centroids(pair, :);
        distances = [sqrt(sum((T - centroids(1, :)).^2, 2)), sqrt(sum((T - centroids(2, :)).^2, 2))];
        axisText = "Score distance to " + names + " centroid";
    else
        error('patworks:plot:ClassScoresModel', ...
            'classScores supports SIMCA and PLSDA models (or pipelines ending in one).');
    end

    spec = patworks.plot.internal.colorSpec(d, []);
    if hasTruth
        spec = patworks.plot.internal.colorSpec(d, truth);
        spec.Label = "Class";
    end
    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "square", options.Visible);
    S = patworks.plotting.Style;
    graphics = struct('Limits', [], 'Boundary', []);
    % Limits from the finite distances and the class limits at 1; a row whose
    % distance is infinite (overflow) is drawn on the upper edge, never left out.
    finite = isfinite(distances);
    top = 1.05 * max([distances(finite); 0]);
    if kind == "SIMCA"
        top = max(top, 1.25);
    end
    top = max(top, eps);
    offScale = isinf(distances);
    useLog = options.LogScale == "all" || (options.LogScale == "auto" && top > 20);
    if useLog
        positive = distances(distances > 0 & finite);
        low = 0.5;
        if ~isempty(positive)
            low = min(0.5, min(positive) / 1.5);
        end
        limits = [low, 1.5 * top];
        edge = 1.25 * top;
        set(ax, 'XScale', 'log', 'YScale', 'log');
    else
        limits = [0, top];
        edge = top;
        if any(offScale(:))
            limits = [0, 1.1 * top];
            edge = 1.05 * top;
        end
    end
    plotted = distances;
    plotted(offScale) = edge;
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
        card = sprintf("Only %s %d  ·  only %s %d", names(1), info.NumOnlyA, names(2), info.NumOnlyB);
        card(2, 1) = sprintf("Both %d  ·  neither %d  ·  %g %% limits", info.NumBoth, ...
            info.NumNeither, 100 * estimator.Confidence);
    else
        nearerA = distances(:, 1) < distances(:, 2);
        info.NumNearerA = nnz(nearerA);
        info.NumNearerB = nnz(~nearerA);
        card = sprintf("Nearer %s %d  ·  nearer %s %d", names(1), info.NumNearerA, ...
            names(2), info.NumNearerB);
    end
    if info.NumOffScale > 0
        card(end+1, 1) = sprintf("%d off scale (drawn on the edge)", info.NumOffScale);
    end
    graphics.Metrics = patworks.plot.internal.card(ax, card);

    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        subtitleText = modelText + "  ·  " + patworks.plot.internal.describeData(d);
    end
    patworks.plot.internal.finish(ax, options.Title, subtitleText, axisText(1), axisText(2));
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end
