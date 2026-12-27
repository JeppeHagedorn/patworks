function h = stability(result, data, options)
    %stability - Plot how often each variable is selected across resamples
    %   H = patworks.plot.stability(RESULT) answers "which variables does
    %   the selection keep choosing when the training samples change?".
    %   RESULT is a result of patworks.modelSelection.selectionStability
    %   (SelectionFrequency, Threshold, XAxis, ...) or a plain vector of
    %   selection frequencies in [0, 1]. The frequency of every variable is
    %   drawn along the axis (bars up to 150 variables, a filled area
    %   above), with a coral dashed line at the stability threshold:
    %   RESULT.Threshold by default. Frequencies are descriptive, not
    %   p-values.
    %
    %   H = patworks.plot.stability(RESULT,D) draws along the axis of the
    %   SpectralData (or matrix) D the selection ran on, with D's mean
    %   spectrum faint in the background (scaled to the 0-1 frequency
    %   axis) so selected variables can be related to spectral features.
    %
    %   Options:
    %       Threshold    - frequency line (default RESULT.Threshold; none
    %                      for a plain vector); [] draws no line
    %       MeanSpectrum - draw D's scaled mean spectrum (default true)
    %       Axis         - axis values without D (default RESULT.XAxis or 1:p)
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per variable (Axis, Index, Frequency, Stable).
    %   H.Info holds Threshold, NumStable, StableIndices, NumVariables and,
    %   for a selectionStability result, NumResamples, MeanPairwiseJaccard
    %   and ChanceAdjustedStability.
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       covariance = @(X, y) abs((X - mean(X)).' * (y - mean(y)));
    %       selector = @(X, y, ~) covariance(X, y) >= max(covariance(X, y)) / 2;
    %       result = patworks.modelSelection.selectionStability(selector, cal.X, cal.Y, ...
    %           NumResamples=30, Metadata=cal.metadata());
    %       patworks.plot.stability(result, cal);
    %
    %   See also patworks.modelSelection.selectionStability, patworks.plot.regions
    arguments
        result
        data = []
        options.Threshold double {mustBeScalarOrEmpty} = NaN
        options.MeanSpectrum (1,1) logical = true
        options.Axis = []
        options.Title (1,1) string = "Selection frequency"
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    isResult = isstruct(result) && isscalar(result) && isfield(result, 'SelectionFrequency');
    if isResult
        frequency = double(result.SelectionFrequency(:));
    elseif isnumeric(result) && isvector(result)
        frequency = double(result(:));
    else
        error('patworks:plot:StabilityResult', ...
            'Supply a selectionStability result or a vector of selection frequencies.');
    end
    if any(frequency < 0 | frequency > 1 | ~isfinite(frequency))
        error('patworks:plot:StabilityResult', 'Selection frequencies must lie in [0, 1].');
    end
    p = numel(frequency);

    threshold = options.Threshold;
    if ~isempty(threshold) && isnan(threshold)
        threshold = [];
        if isResult && isfield(result, 'Threshold')
            threshold = double(result.Threshold);
        end
    end

    d = [];
    if ~isempty(data)
        d = patworks.plot.internal.asData(data);
        if d.NumVariables ~= p
            error('patworks:plot:Axis', 'D has %d variables but the frequencies have %d.', ...
                d.NumVariables, p);
        end
    end
    xText = "Variable (index)";
    if ~isempty(options.Axis)
        x = reshape(double(options.Axis), [], 1);
        xText = "Variable";
    elseif ~isempty(d)
        x = d.Axis(:);
        xText = d.axisLabel();
    elseif isResult && isfield(result, 'XAxis') && numel(result.XAxis) == p
        x = reshape(double(result.XAxis), [], 1);
        if ~isequal(x, (1:p).')
            xText = "Variable";
        end
    else
        x = (1:p).';
    end
    if numel(x) ~= p
        error('patworks:plot:Axis', 'Axis needs one value per variable (%d).', p);
    end
    stable = false(p, 1);
    if ~isempty(threshold)
        stable = frequency >= threshold;
    end

    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "spectral", options.Visible);
    S = patworks.plotting.Style;
    tab = patworks.plotting.internal.colorMap('tab10');
    graphics = struct('Spectrum', [], 'Frequency', [], 'Threshold', [], 'Legend', [], 'Metrics', []);
    handles = gobjects(0, 1);
    if ~isempty(d) && options.MeanSpectrum
        meanSpectrum = mean(d.X, 1, 'omitnan');
        span = max(meanSpectrum) - min(meanSpectrum);
        if span > 0
            scaled = (meanSpectrum - min(meanSpectrum)) / span;
            graphics.Spectrum = plot(ax, x, scaled, '-', 'Color', [0.55 0.55 0.55 0.55], ...
                'LineWidth', 1.2, 'DisplayName', "Mean spectrum (scaled)");
            handles(end+1, 1) = graphics.Spectrum;
        end
    end
    if p <= 150
        graphics.Frequency = bar(ax, x, frequency, 1, 'FaceColor', tab(1, :), 'EdgeColor', 'none', ...
            'FaceAlpha', 0.85, 'DisplayName', "Selection frequency");
    else
        graphics.Frequency = area(ax, x, frequency, 'FaceColor', tab(1, :), 'EdgeColor', tab(1, :) * 0.8, ...
            'FaceAlpha', 0.6, 'DisplayName', "Selection frequency");
    end
    patworks.plotting.internal.attachDataTips(graphics.Frequency, {}, XLabel=xText, YLabel="Frequency");
    handles(end+1, 1) = graphics.Frequency;
    if ~isempty(threshold)
        coral = patworks.plotting.internal.colorRgb(S.ThresholdColor);
        graphics.Threshold = yline(ax, threshold, '--', 'Color', coral, 'LineWidth', 1.2, ...
            'DisplayName', "Threshold " + patworks.plot.internal.formatValue(threshold));
        handles(end+1, 1) = graphics.Threshold;
    end
    ylim(ax, [0 1.05]);
    ax.XLimitMethod = 'tight';
    if numel(handles) > 1
        graphics.Legend = patworks.plotting.internal.enableInteractiveLegend(ax, handles, ...
            get(handles, 'DisplayName'), 'Location', 'northoutside', 'Orientation', 'horizontal');
        if isgraphics(graphics.Legend)
            graphics.Legend.Box = 'off';   % outside: the mean spectrum can reach every corner
        end
    end

    card = strings(0, 1);
    if ~isempty(threshold)
        card(end+1, 1) = sprintf("%d of %d variables selected in ≥ %s of resamples", ...
            nnz(stable), p, patworks.plot.internal.formatValue(threshold));
    end
    if isResult && isfield(result, 'MeanPairwiseJaccard') && isfinite(result.MeanPairwiseJaccard)
        card(end+1, 1) = "Mean pairwise Jaccard " + ...
            patworks.plot.internal.formatValue(result.MeanPairwiseJaccard);
    end
    if isResult && isfield(result, 'ChanceAdjustedStability') && isfinite(result.ChanceAdjustedStability)
        card(end+1, 1) = "Chance-adjusted stability " + ...
            patworks.plot.internal.formatValue(result.ChanceAdjustedStability);
    end
    if ~isempty(card)
        graphics.Metrics = patworks.plot.internal.card(ax, card);
    end

    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        pieces = strings(0, 1);
        if isResult && isfield(result, 'SuccessfulResamples')
            pieces(end+1) = sprintf("%d resamples", result.SuccessfulResamples);
            if isfield(result, 'FailedResamples') && result.FailedResamples > 0
                pieces(end) = pieces(end) + sprintf(" (%d failed)", result.FailedResamples);
            end
        end
        pieces(end+1) = sprintf("%d variables", p);
        if ~isempty(d)
            pieces(end+1) = patworks.plot.internal.describeData(d);
        end
        subtitleText = strjoin(pieces, "  ·  ");
    end
    patworks.plot.internal.finish(ax, options.Title, subtitleText, xText, ...
        "Selection frequency (fraction of resamples)");

    data = table(x, (1:p).', frequency, stable, ...
        'VariableNames', {'Axis', 'Index', 'Frequency', 'Stable'});
    info = struct('Threshold', NaN, 'NumStable', nnz(stable), 'StableIndices', find(stable).', ...
        'NumVariables', p);
    if ~isempty(threshold)
        info.Threshold = threshold;
    end
    if isResult
        if isfield(result, 'SuccessfulResamples')
            info.NumResamples = result.SuccessfulResamples;
        end
        if isfield(result, 'MeanPairwiseJaccard')
            info.MeanPairwiseJaccard = result.MeanPairwiseJaccard;
        end
        if isfield(result, 'ChanceAdjustedStability')
            info.ChanceAdjustedStability = result.ChanceAdjustedStability;
        end
    end
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end
