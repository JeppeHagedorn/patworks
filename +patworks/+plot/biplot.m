function h = biplot(model, data, options)
    %biplot - Plot sample scores and variable loadings of two components together
    %   H = patworks.plot.biplot(MODEL) answers "which variables make these
    %   samples different?". It draws the calibration scores of two
    %   components of a fitted PCA, PLS, PLSDA or pipeline ending in one as
    %   points and the X loadings of the same components as arrows from the
    %   origin, in one view (Gabriel 1971). A sample lies far along an
    %   arrow when it has a high value of that variable (relative to the
    %   mean). Use scores for the samples alone (with the T² ellipse),
    %   loadings for loadings along a spectral axis, and
    %   correlationLoadings to see how much of each variable two
    %   components explain.
    %
    %   H = patworks.plot.biplot(MODEL,D) projects the SpectralData (or
    %   matrix) D through MODEL (its preprocessing first) and takes the
    %   sample IDs, ColorBy columns, feature names and axis from D.
    %
    %   Scaling. With T = U·S the scores and P the X loadings of the two
    %   components (S = diag of the norms of the calibration score columns:
    %   the singular values for PCA), the points are U·S^α and the arrows
    %   P·S^(1-α), so point · arrow reproduces T·P', the rank-2
    %   approximation of the centred (preprocessed) X, for every α:
    %       "symmetric" (α = 0.5, default) - compromise for reading samples
    %                    and variables together; neither distances nor
    %                    angles are exact
    %       "scores"    (α = 1, row-principal, distance biplot) - points are
    %                    the scores T: distances between samples equal the
    %                    distances between their rank-2 approximations
    %       "loadings"  (α = 0, column-principal, correlation biplot) -
    %                    arrows are P·S: for PCA their lengths are sqrt(n-1)
    %                    times the SD of each variable's rank-2
    %                    approximation and the cosine of the angle between
    %                    two arrows approximates the correlation of the
    %                    variables
    %   PLS and PLSDA models use their X scores (XScores) and X loadings
    %   (XLoadings); PLS loadings are not orthonormal, so "scores" keeps
    %   distances within the score plane only.
    %
    %   Options:
    %       Components     - two components to plot (default [1 2])
    %       Scaling        - "symmetric" (default), "scores" or "loadings"
    %       ColorBy        - response name, Samples column, "role" or vector
    %                        (as for plot.scores; default none)
    %       Labels         - sample labels: false (default), true (the
    %                        SampleIDs) or one text per sample
    %       VariableLabels - one text per model variable (default: the
    %                        feature names of D, else the axis values)
    %       MaxVariables   - draw the N variables with the largest loading
    %                        norm in the two components (default 30), or
    %                        "all": every variable; more than 30 are then
    %                        drawn as one faint line through points in
    %                        axis order, without arrows or labels
    %       ShowArrows     - draw the variables as arrows from the origin
    %                        (default true); false draws diamonds
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per sample, then one per variable: Type
    %   ("sample" or "variable"), Index, Label, Coordinates (the scaled
    %   scores or loadings, 1-by-2) and Drawn (variables drawn). H.Info
    %   holds Components, Scaling, Alpha, ExplainedVariance (percent X
    %   variance of the two components), SingularValues (S), Scores
    %   (n-by-2), Loadings (p-by-2, scaled), Selected (drawn variables),
    %   LoadingDisplayFactor and Arrows.
    %
    %   To explore instead (step through components, click a sample to mark
    %   it in every view, plot any two diagnostics), use
    %   patworks.inspect(MODEL,D).
    %
    %   Example:
    %       d = patworks.datasets.load("iris");
    %       model = fit(patworks.decomposition.PCA(NumComponents=2), d);
    %       h = patworks.plot.biplot(model, d, ColorBy="Class");
    %       h.Info.ExplainedVariance
    %
    %   Notes:
    %       Arrows are drawn multiplied by one factor (LoadingDisplayFactor,
    %       in the subtitle) so they span 80 % of the score cloud; their
    %       directions and relative lengths are unchanged and Data holds
    %       the unmultiplied loadings. Both axes are coordinates of the same
    %       factorisation, so they share units and are drawn with equal
    %       aspect: angles and projections read true.
    %       For spectra, the selected variables are those with the largest
    %       norm of the scaled loadings in the two components.
    %       Reference: Gabriel (1971) Biometrika 58:453-467; Gower, Lubbe
    %       and le Roux (2011) Understanding Biplots, Wiley.
    %
    %   See also patworks.plot.scores, patworks.plot.loadings,
    %       patworks.plot.correlationLoadings, patworks.plot.loadingsHeatmap,
    %       patworks.inspect
    arguments
        model
        data = []
        options.Components (1,2) double {mustBeInteger, mustBePositive} = [1 2]
        options.Scaling (1,1) string {mustBeMember(options.Scaling, ["symmetric","scores","loadings"])} = "symmetric"
        options.ColorBy = []
        options.Labels = false
        options.VariableLabels = []
        options.MaxVariables {mustBeVariableCount} = 30
        options.ShowArrows (1,1) logical = true
        options.Title (1,1) string = "Biplot"
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    patworks.plot.internal.requireFitted(model);
    [modelText, estimator, prep] = patworks.plot.internal.describeModel(model);
    P = patworks.plot.internal.latentLoadings(estimator, "loadings");
    if ~isprop(estimator, 'XScores') || isempty(estimator.XScores)
        error('patworks:plot:NoScores', ...
            'The model (or the last pipeline step) must be a fitted latent-variable model with XScores.');
    end
    calibration = double(estimator.XScores);
    c = options.Components;
    patworks.plot.internal.componentPair(c, min(size(calibration, 2), size(P, 2)));
    p = size(P, 1);

    alphas = struct('symmetric', 0.5, 'scores', 1, 'loadings', 0);
    alpha = alphas.(options.Scaling);
    singular = sqrt(sum(calibration(:, c).^2, 1));
    singular(~(singular > 0)) = 1;      % a zero component: leave it unscaled

    if isempty(data)
        T = calibration;
        d = patworks.SpectralData(zeros(size(T, 1), 0));
        dataText = "calibration, n = " + string(size(T, 1));
    else
        d = patworks.plot.internal.asData(data);
        [~, T] = patworks.plot.internal.latentInput(model, estimator, d);
        dataText = patworks.plot.internal.describeData(d);
    end
    n = size(T, 1);
    scores = T(:, c) .* singular.^(alpha - 1);
    loadings = P(:, c) .* singular.^(1 - alpha);

    [axisValues, ~, axisData] = patworks.plot.internal.aModelAxis(estimator, prep, data);
    names = patworks.plot.internal.variableLabels(axisData, axisValues, p, options.VariableLabels);
    sampleText = sampleLabels(options.Labels, d, n);

    % Variables to draw: the largest loading norms in the two components.
    norms = sqrt(sum(loadings.^2, 2));
    showAll = ~isnumeric(options.MaxVariables);
    if showAll
        selected = (1:p).';
    else
        [~, order] = sort(norms, 'descend');
        selected = sort(order(1:min(p, double(options.MaxVariables))));
    end
    arrowLimit = 30;
    trajectory = showAll && p > arrowLimit;
    arrows = options.ShowArrows && ~trajectory;

    scoreRadius = max(sqrt(sum(scores.^2, 2)));
    loadingRadius = max(norms(selected));
    factor = 1;
    if isfinite(scoreRadius) && scoreRadius > 0 && isfinite(loadingRadius) && loadingRadius > 0
        factor = 0.8 * scoreRadius / loadingRadius;
    end
    drawn = factor * loadings;

    [xPercent, ~, prefix, axisLabels] = patworks.plot.internal.aExplained(estimator, c);
    explained = NaN(1, 2);
    if numel(xPercent) >= max(c)
        explained = xPercent(c);
    end

    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "square", options.Visible);
    S = patworks.plotting.Style;
    tab10 = patworks.plotting.internal.colorMap('tab10');
    variableColor = tab10(6, :);        % brown: never a role colour or coral
    graphics = struct();
    graphics.ZeroLines = [xline(ax, 0, ':', 'Color', S.ZeroLineColor, 'HandleVisibility', 'off'); ...
        yline(ax, 0, ':', 'Color', S.ZeroLineColor, 'HandleVisibility', 'off')];
    spec = patworks.plot.internal.colorSpec(d, options.ColorBy);
    [graphics.Points, legendLabels, graphics.Colorbar] = patworks.plot.internal.drawPoints( ...
        ax, scores(:, 1), scores(:, 2), spec, d.SampleID, XLabel=axisLabels(1), YLabel=axisLabels(2));
    if isempty(legendLabels)
        legendLabels = "Samples";
        graphics.Points = graphics.Points(1);
    end

    variableName = "Variables";
    if trajectory
        graphics.Variables = plot(ax, drawn(:, 1), drawn(:, 2), '-o', ...
            'Color', [variableColor 0.35], 'LineWidth', 0.8, 'MarkerSize', 3, ...
            'MarkerFaceColor', variableColor, 'MarkerEdgeColor', 'none', 'DisplayName', variableName);
        patworks.plotting.internal.attachDataTips(graphics.Variables, ...
            {'Variable', names(:)}, XLabel=axisLabels(1), YLabel=axisLabels(2));
    elseif arrows
        k = numel(selected);
        graphics.Variables = quiver(ax, zeros(k, 1), zeros(k, 1), drawn(selected, 1), ...
            drawn(selected, 2), 0, 'Color', variableColor, 'LineWidth', 1.1, ...
            'MaxHeadSize', 0.15, 'DisplayName', variableName);
        patworks.plotting.internal.attachDataTips(graphics.Variables, ...
            {'Variable', names(selected).'});
    else
        graphics.Variables = scatter(ax, drawn(selected, 1), drawn(selected, 2), 0.7 * S.MarkerSize, ...
            variableColor, 'd', 'filled', 'DisplayName', variableName);
        patworks.plotting.internal.attachDataTips(graphics.Variables, ...
            {'Variable', names(selected).'}, XLabel=axisLabels(1), YLabel=axisLabels(2));
    end

    ax.DataAspectRatio = [1 1 1];
    if trajectory
        ax.XLimitMethod = 'padded';
        ax.YLimitMethod = 'padded';
    else
        % Fixed before the labels are placed: a label is turned inwards when
        % it would cross the frame, so the frame must not move afterwards.
        shown = [0 0; scores; drawn(selected, :)];
        xlim(ax, paddedRange(shown(:, 1)));
        ylim(ax, paddedRange(shown(:, 2)));
    end
    graphics.VariableLabels = gobjects(0, 1);
    if ~trajectory
        graphics.VariableLabels = patworks.plot.internal.outwardLabels(ax, ...
            drawn(selected, 1), drawn(selected, 2), names(selected), variableColor);
    end
    graphics.SampleLabels = gobjects(0, 1);
    if ~isempty(sampleText)
        graphics.SampleLabels = patworks.plot.internal.outwardLabels(ax, ...
            scores(:, 1), scores(:, 2), sampleText, [0.30 0.30 0.30]);
    end

    % A named corner: with an equal data aspect MATLAB's "best" can put the
    % legend over the frame and the tick labels.
    entries = [legendLabels(:); variableName];
    graphics.Legend = patworks.plotting.internal.enableInteractiveLegend(ax, ...
        [graphics.Points(:); graphics.Variables], cellstr(entries), ...
        'Location', patworks.plotting.internal.chooseCorner(ax, ...
        BoxSize=[0.36, max(0.24, 0.05 + 0.05 * numel(entries))]));

    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        subtitleText = modelText + "  ·  " + dataText + "  ·  " + options.Scaling + ...
            sprintf(" (α = %g)", alpha) + "  ·  arrows ×" + ...
            patworks.plot.internal.formatValue(factor);
    end
    patworks.plot.internal.finish(ax, options.Title, subtitleText, axisLabels(1), axisLabels(2));

    type = [repmat("sample", n, 1); repmat("variable", p, 1)];
    labelColumn = [string(d.SampleID(:)); names(:)];
    isDrawn = [true(n, 1); ismember((1:p).', selected)];
    data = table(type, [(1:n).'; (1:p).'], labelColumn, [scores; loadings], isDrawn, ...
        'VariableNames', {'Type', 'Index', 'Label', 'Coordinates', 'Drawn'});
    info = struct('Components', c, 'Prefix', prefix, 'Scaling', options.Scaling, 'Alpha', alpha, ...
        'ExplainedVariance', explained, 'SingularValues', singular, 'Scores', scores, ...
        'Loadings', loadings, 'Selected', selected, 'LoadingDisplayFactor', factor, ...
        'Arrows', arrows, 'Preprocessed', ~isempty(prep));
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end

function range = paddedRange(values)
    % Limits with 7 % free on both sides; VALUES holds at least the origin.
    values = values(isfinite(values));
    range = [min(values), max(values)];
    pad = 0.07 * diff(range);
    if ~(pad > 0)
        pad = 1;
    end
    range = range + [-pad, pad];
end

function text = sampleLabels(labels, d, n)
    % Sample labels: none, the SampleIDs, or one supplied text per sample.
    if (islogical(labels) || isnumeric(labels)) && isscalar(labels)
        text = strings(0, 1);
        if labels
            text = string(d.SampleID(:));
        end
        return
    end
    if ~(isstring(labels) || iscellstr(labels) || ischar(labels) || iscategorical(labels)) ...
            || numel(string(labels)) ~= n
        error('patworks:plot:Labels', ...
            'Labels must be true, false or one text per sample (%d).', n);
    end
    text = reshape(string(labels), [], 1);
end

function mustBeVariableCount(value)
    % A positive whole number or "all".
    ok = false;
    if (isstring(value) || ischar(value)) && isscalar(string(value))
        ok = lower(string(value)) == "all";
    elseif isnumeric(value) && isscalar(value) && isreal(value)
        ok = isfinite(value) && value >= 1 && value == round(value);
    end
    if ~ok
        error('patworks:plot:MaxVariables', 'MaxVariables must be a positive whole number or "all".');
    end
end
