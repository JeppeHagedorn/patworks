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
    %   Points are coloured by the true class (D.Samples.Class) when known.
    %   MODEL may be a pipeline ending in SIMCA or PLSDA.
    %
    %   Options:
    %       Classes - the two classes to compare (default the first two)
    %       Truth   - true labels instead of D.Samples.Class ([] to skip)
    %       Scale   - "auto" (default: log axes when distances exceed 20),
    %                 "linear" or "log"
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per sample (SampleID, Class, DistanceA,
    %   DistanceB, plus InA/InB for SIMCA); H.Info holds the classes, the
    %   limits and, for SIMCA, how many samples fall in each region.
    %
    %   Example:
    %       d = patworks.datasets.load("iris");
    %       model = fit(patworks.classification.SIMCA(NumComponents=2), d.X, d.Samples.Class);
    %       patworks.plot.classScores(model, d, Classes=["versicolor" "virginica"]);
    %
    %   See also patworks.classification.SIMCA, patworks.classification.PLSDA,
    %       patworks.plot.confusion
    arguments
        model
        data
        options.Classes (1,:) string = strings(1, 0)
        options.Truth = []
        options.Scale (1,1) string {mustBeMember(options.Scale, ["auto","linear","log"])} = "auto"
        options.Title (1,1) string = "Class distances"
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible (1,1) string = "on"
    end
    d = patworks.plot.internal.asData(data);
    [estimator, Xp, modelText] = patworks.plot.internal.cClassifierInput(model, d);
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

    truth = strings(d.NumSamples, 1);
    hasTruth = false;
    if ~isempty(options.Truth)
        truth = reshape(string(options.Truth), [], 1);
        hasTruth = true;
    elseif ismember('Class', d.Samples.Properties.VariableNames)
        truth = reshape(string(d.Samples.Class), [], 1);
        hasTruth = true;
    end
    if numel(truth) ~= d.NumSamples
        error('patworks:plot:NoClass', 'Truth needs one label per sample (%d).', d.NumSamples);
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
    top = 1.05 * max([distances(:); 0]);
    if kind == "SIMCA"
        top = max(top, 1.25);
    end
    top = max(top, eps);
    useLog = options.Scale == "log" || (options.Scale == "auto" && top > 20);
    if useLog
        positive = distances(distances > 0 & isfinite(distances));
        low = 0.5;
        if ~isempty(positive)
            low = min(0.5, min(positive) / 1.5);
        end
        limits = [low, 1.5 * top];
        set(ax, 'XScale', 'log', 'YScale', 'log');
    else
        limits = [0, top];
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
        ax, distances(:, 1), distances(:, 2), spec, d.SampleID, XLabel=axisText(1), YLabel=axisText(2));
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
        graphics.Legend = patworks.plotting.internal.enableInteractiveLegend(ax, ...
            legendHandles, cellstr(legendLabels), 'Location', 'northeast');
    end

    info = struct('Kind', kind, 'Classes', names, 'Rule', "", 'Confidence', NaN, ...
        'Limits', [NaN NaN], 'Scale', string(ax.XScale));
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
    graphics.Metrics = patworks.plotting.internal.metricsBox(ax, card, Location="auto");

    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        subtitleText = modelText + "  ·  " + patworks.plot.internal.describeData(d);
    end
    patworks.plot.internal.finish(ax, options.Title, subtitleText, axisText(1), axisText(2));
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end
