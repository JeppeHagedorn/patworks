function h = correlationLoadings(model, data, options)
    %correlationLoadings - Plot each variable's correlation with two component scores
    %   H = patworks.plot.correlationLoadings(MODEL,D) answers "how much of
    %   each variable do these two components explain?". For every
    %   variable of the calibration data D (SpectralData or matrix) it
    %   computes Pearson's r with the scores of two components of a fitted
    %   PCA, PLS, PLSDA or pipeline ending in one, and draws the pair as a
    %   point inside the unit circle (Martens and Martens 2001). The
    %   squared distance from the origin, r1² + r2², is the fraction of the
    %   variable's variance the two components explain: points on the outer
    %   circle (radius 1) are explained fully, points outside the inner
    %   circle (radius sqrt(0.5)) by more than half. Unlike loadings and
    %   biplot, the view does not depend on the variables' scale, so
    %   strong and weak signals are compared fairly. Use loadings for the
    %   spectral shape and biplot to place the samples as well.
    %
    %   D must be the data the model was fitted on (or a set like it).
    %   For a pipeline it is routed through the fitted preprocessing first,
    %   so the correlations are those of the X the final model sees.
    %
    %   Options:
    %       Components     - two components (default [1 2])
    %       Highlight      - variables to label: "outer" (default: those
    %                        between the circles, at most 20, largest
    %                        r1²+r2² first), "none", "all", indices or labels
    %       VariableLabels - one text per model variable (default: the
    %                        feature names of D, else the axis values)
    %       ColorBy        - "explained" (default; viridis by r1²+r2²) or
    %                        "none"
    %       ShowResponses  - also draw the correlation of each response (PLS:
    %                        D.Y; PLSDA: 0/1 class membership) with the two
    %                        scores, as orange diamonds (default true;
    %                        ignored for PCA and data without responses)
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per variable (Variable, Label, Axis,
    %   Correlations: r with the two components, ExplainedFraction:
    %   r1²+r2², Highlighted). H.Info holds Components, InnerRadius
    %   (sqrt(0.5)), OuterRadius (1), NumOuter (variables with r1²+r2² >=
    %   0.5), ResponseCorrelations (q-by-2), ResponseNames and N.
    %
    %   Example:
    %       d = patworks.datasets.load("iris");
    %       model = fit(patworks.decomposition.PCA(NumComponents=2), d);
    %       h = patworks.plot.correlationLoadings(model, d);
    %       h.Data(:, ["Label" "ExplainedFraction"])
    %
    %   Notes:
    %       Both axes are correlations, so they share units: the plot uses
    %       equal aspect and limits [-1.05 1.05]. The circles are grey
    %       reference lines (solid at 100 %, dashed at 50 %), not limits.
    %       Constant variables have no correlation (NaN) and are not drawn.
    %       Reference: Martens and Martens (2001) Multivariate Analysis of
    %       Quality: An Introduction, Wiley (correlation loadings).
    %
    %   See also patworks.plot.biplot, patworks.plot.loadings,
    %       patworks.plot.scores, patworks.plot.correlation
    arguments
        model
        data
        options.Components (1,2) double {mustBeInteger, mustBePositive} = [1 2]
        options.Highlight = "outer"
        options.VariableLabels = []
        options.ColorBy (1,1) string {mustBeMember(options.ColorBy, ["explained","none"])} = "explained"
        options.ShowResponses (1,1) logical = true
        options.Title (1,1) string = "Correlation loadings"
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
    c = options.Components;
    patworks.plot.internal.componentPair(c, min(size(estimator.XScores, 2), size(P, 2)));
    p = size(P, 1);
    d = patworks.plot.internal.asData(data);
    if d.NumSamples < 3
        error('patworks:plot:TooFewSamples', 'Correlation loadings need at least three samples.');
    end
    [X, T] = patworks.plot.internal.latentInput(model, estimator, d);
    R = columnCorrelation(X, T(:, c));
    explained = sum(R.^2, 2);
    [axisValues, ~, axisData] = patworks.plot.internal.aModelAxis(estimator, prep, d);
    names = patworks.plot.internal.variableLabels(axisData, axisValues, p, options.VariableLabels);
    highlighted = resolveHighlight(options.Highlight, names, explained);
    responseR = zeros(0, 2);
    responseNames = strings(0, 1);
    if options.ShowResponses
        [responseR, responseNames] = responseCorrelations(estimator, d, T(:, c));
    end

    [~, ~, prefix, componentLabels] = patworks.plot.internal.aExplained(estimator, c);
    xText = "Correlation with " + componentLabels(1);
    yText = "Correlation with " + componentLabels(2);

    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "square", options.Visible);
    S = patworks.plotting.Style;
    tab10 = patworks.plotting.internal.colorMap('tab10');
    reference = patworks.plotting.internal.colorRgb(S.ReferenceColor);
    graphics = struct();
    graphics.ZeroLines = [xline(ax, 0, ':', 'Color', S.ZeroLineColor, 'HandleVisibility', 'off'); ...
        yline(ax, 0, ':', 'Color', S.ZeroLineColor, 'HandleVisibility', 'off')];
    theta = linspace(0, 2*pi, 361);
    inner = sqrt(0.5);
    graphics.OuterCircle = plot(ax, cos(theta), sin(theta), '-', 'Color', reference, ...
        'LineWidth', 1.0, 'DisplayName', "100 % explained");
    graphics.InnerCircle = plot(ax, inner * cos(theta), inner * sin(theta), '--', ...
        'Color', reference, 'LineWidth', 1.0, 'DisplayName', "50 % explained");

    graphics.Colorbar = [];
    common = {'filled', 'MarkerFaceAlpha', S.MarkerAlpha, 'MarkerEdgeColor', [1 1 1], 'LineWidth', 0.4};
    markerSize = S.MarkerSize;
    if p > 100
        markerSize = 0.5 * S.MarkerSize;
    end
    if options.ColorBy == "explained"
        graphics.Points = scatter(ax, R(:, 1), R(:, 2), markerSize, explained, 'o', common{:}, ...
            'DisplayName', "Variables");
        colormap(ax, patworks.plotting.internal.colorMap('viridis'));
        clim(ax, [0 1]);
        graphics.Colorbar = colorbar(ax);
        graphics.Colorbar.Label.String = "Explained fraction r1² + r2²";
        graphics.Colorbar.Label.Interpreter = 'none';
        graphics.Colorbar.FontSize = S.ColorbarFontSize;
    else
        graphics.Points = scatter(ax, R(:, 1), R(:, 2), markerSize, tab10(1, :), 'o', common{:}, ...
            'DisplayName', "Variables");
    end
    patworks.plotting.internal.attachDataTips(graphics.Points, ...
        {'Variable', names(:); 'Explained', explained}, XLabel=xText, YLabel=yText);

    graphics.Responses = [];
    responseColor = tab10(2, :);
    if ~isempty(responseR)
        graphics.Responses = scatter(ax, responseR(:, 1), responseR(:, 2), 1.4 * S.MarkerSize, ...
            responseColor, 'd', 'filled', 'MarkerEdgeColor', [1 1 1], 'LineWidth', 0.6, ...
            'DisplayName', "Responses");
        patworks.plotting.internal.attachDataTips(graphics.Responses, ...
            {'Response', responseNames(:)}, XLabel=xText, YLabel=yText);
    end

    ax.DataAspectRatio = [1 1 1];
    xlim(ax, [-1.05 1.05]);
    ylim(ax, [-1.05 1.05]);
    graphics.Labels = patworks.plot.internal.outwardLabels(ax, R(highlighted, 1), ...
        R(highlighted, 2), names(highlighted), [0.2 0.2 0.2]);
    graphics.ResponseLabels = gobjects(0, 1);
    if ~isempty(responseR)
        graphics.ResponseLabels = patworks.plot.internal.outwardLabels(ax, responseR(:, 1), ...
            responseR(:, 2), responseNames, responseColor);
    end

    series = graphics.Points;
    seriesNames = "Variables";
    if ~isempty(graphics.Responses)
        series = [series; graphics.Responses];
        seriesNames(end+1) = "Responses";
    end
    series = [series; graphics.OuterCircle; graphics.InnerCircle];
    seriesNames = [seriesNames, "100 % explained", "50 % explained"];
    graphics.Legend = patworks.plotting.internal.enableInteractiveLegend(ax, series, ...
        cellstr(seriesNames), 'Location', legendPlace(ax, [R; responseR]));

    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        subtitleText = modelText + "  ·  " + patworks.plot.internal.describeData(d) + ...
            sprintf("  ·  %d of %d variables beyond 50 %%", nnz(explained >= 0.5), p);
    end
    patworks.plot.internal.finish(ax, options.Title, subtitleText, xText, yText);

    data = table((1:p).', names(:), axisValues(:), R, explained, highlighted(:), ...
        'VariableNames', {'Variable', 'Label', 'Axis', 'Correlations', 'ExplainedFraction', 'Highlighted'});
    info = struct('Components', c, 'Prefix', prefix, 'InnerRadius', inner, 'OuterRadius', 1, ...
        'NumOuter', nnz(explained >= 0.5), 'ResponseCorrelations', responseR, ...
        'ResponseNames', responseNames, 'N', d.NumSamples, 'Preprocessed', ~isempty(prep));
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end

function location = legendPlace(ax, points)
    % A named corner: with an equal data aspect MATLAB's "best" can put the
    % legend over the frame. The circles pass every corner and have far more
    % points than the variables, so the variables are counted on their own.
    corners = ["northeast", "northwest", "southeast", "southwest"];
    side = [1 1; -1 1; 1 -1; -1 -1];
    boxSize = [0.42, 0.24];                    % share of the axes (-1.05 to 1.05)
    points = points(all(isfinite(points), 2), :);
    count = zeros(1, 4);
    for k = 1:4
        count(k) = nnz(all(points .* side(k, :) > 1.05 - 2.1 * boxSize, 2));
    end
    location = patworks.plotting.internal.chooseCorner(ax, Prefer=corners, ...
        Exclude=corners(count > min(count)), BoxSize=boxSize);
end

function R = columnCorrelation(X, T)
    % Pearson r between every column of X (n-by-p) and of T (n-by-k);
    % constant columns of X give NaN.
    n = size(X, 1);
    Xc = X - mean(X, 1);
    Tc = T - mean(T, 1);
    sx = sqrt(sum(Xc.^2, 1));
    st = sqrt(sum(Tc.^2, 1));
    R = (Xc.' * Tc) ./ (sx.' * st);
    flat = sx <= 1e-12 * sqrt(n) * max(abs(X), [], 1);
    R(flat, :) = NaN;
    R(:, ~(st > 0)) = NaN;
    R(R > 1) = 1;                      % rounding guard; NaN stays NaN
    R(R < -1) = -1;
end

function [R, names] = responseCorrelations(estimator, d, T)
    % Correlations of the responses (PLS) or class indicators (PLSDA).
    R = zeros(0, 2);
    names = strings(0, 1);
    if ~isprop(estimator, 'YLoadings') || isempty(estimator.YLoadings)
        return
    end
    if isprop(estimator, 'Classes') && ~isempty(estimator.Classes)
        try
            labels = string(d.classLabels());
        catch
            return
        end
        classes = string(estimator.Classes(:));
        Y = double(labels(:) == classes.');
        names = "Class " + classes;
    else
        if d.NumResponses == 0
            return
        end
        Y = d.Y;
        names = reshape(d.ResponseNames, [], 1);
    end
    R = NaN(size(Y, 2), 2);
    for k = 1:size(Y, 2)
        keep = isfinite(Y(:, k));
        if nnz(keep) >= 3
            R(k, :) = columnCorrelation(Y(keep, k), T(keep, :));
        end
    end
end

function mask = resolveHighlight(spec, names, explained)
    % Logical p-by-1 mask of the variables to label.
    p = numel(names);
    mask = false(p, 1);
    maxOuter = 20;
    keywords = ["outer", "none", "all"];
    if (isstring(spec) || ischar(spec)) && isscalar(string(spec)) && any(lower(string(spec)) == keywords)
        switch lower(string(spec))
            case "outer"
                outer = find(explained >= 0.5);
                [~, order] = sort(explained(outer), 'descend');
                mask(outer(order(1:min(maxOuter, numel(outer))))) = true;
            case "all"
                mask(:) = true;
        end
    elseif isnumeric(spec) && isreal(spec) && all(isfinite(spec(:))) ...
            && all(spec(:) >= 1 & spec(:) <= p & spec(:) == round(spec(:)))
        mask(spec(:)) = true;
    elseif isstring(spec) || iscellstr(spec) || ischar(spec)
        wanted = string(spec);
        [found, where] = ismember(wanted, names);
        if ~all(found)
            error('patworks:plot:Highlight', 'No variable labelled %s.', ...
                strjoin("""" + wanted(~found) + """", ", "));
        end
        mask(where) = true;
    else
        error('patworks:plot:Highlight', ['Highlight must be "outer", "none", "all", ' ...
            'variable indices in 1..%d or variable labels.'], p);
    end
    mask = mask & isfinite(explained);
end
