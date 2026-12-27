function h = permutation(result, options)
    %permutation - Plot a response-permutation null distribution
    %   H = patworks.plot.permutation(RESULT) answers "is the model better
    %   than chance?" for a result of patworks.modelSelection.permutationTest.
    %   The statistics of the permuted-response fits are a grey histogram
    %   (the null distribution), the statistic of the real responses is a
    %   dark solid line, and the critical value at significance Alpha is a
    %   coral dashed line: an observed value beyond it (above for
    %   Direction "maximize", below for "minimize") gives p <= Alpha.
    %
    %   The critical value is the order statistic of the null that the
    %   permutation p-value (1 + #extreme) / (1 + B) uses: with B
    %   permutations and m = floor(Alpha*(B+1)) - 1 extreme draws allowed,
    %   it is the (B-m)-th smallest null value (maximize) or the (m+1)-th
    %   (minimize). When 1/(B+1) > Alpha no outcome can be significant;
    %   the line is then omitted and the card says so.
    %
    %   Options:
    %       Alpha          - significance level (default 0.05)
    %       StatisticLabel - x label (default "Test statistic")
    %       NumBins        - histogram bins (default max(5, ceil(sqrt(B))))
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per histogram bin (BinLow, BinHigh, Count).
    %   H.Info holds Observed, PValue, NumPermutations, Direction, Alpha,
    %   CriticalValue (NaN when not attainable), Significant and
    %   NullStatistics.
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       folds = mod((0:cal.NumSamples-1).', 5) + 1;
    %       workflow = @(X, y) getfield(patworks.modelSelection.crossValidate( ...
    %           patworks.regression.PLS(NumComponents=3), X, y, FoldIDs=folds, ...
    %           Scoring="rmse"), 'Score');
    %       result = patworks.modelSelection.permutationTest(workflow, cal.X, cal.Y, ...
    %           Direction="minimize", NumPermutations=99);
    %       patworks.plot.permutation(result, StatisticLabel="RMSECV (% Plato)");
    %
    %   See also patworks.modelSelection.permutationTest, patworks.plot.cvCurve
    arguments
        result (1,1) struct
        options.Alpha (1,1) double {mustBeGreaterThan(options.Alpha, 0), mustBeLessThan(options.Alpha, 1)} = 0.05
        options.StatisticLabel (1,1) string = "Test statistic"
        options.NumBins double {mustBeScalarOrEmpty, mustBeInteger, mustBePositive} = []
        options.Title (1,1) string = "Response permutation test"
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    if ~all(isfield(result, {'ObservedStatistic', 'NullStatistics'}))
        error('patworks:plot:PermutationResult', ...
            'Supply a result of patworks.modelSelection.permutationTest.');
    end
    nullScores = double(result.NullStatistics(:));
    observed = double(result.ObservedStatistic);
    B = numel(nullScores);
    direction = "maximize";
    if isfield(result, 'Direction')
        direction = string(result.Direction);
    end
    if isfield(result, 'PValue')
        pValue = double(result.PValue);
    elseif direction == "maximize"
        pValue = (1 + nnz(nullScores >= observed)) / (1 + B);
    else
        pValue = (1 + nnz(nullScores <= observed)) / (1 + B);
    end

    % Largest number of null draws at least as extreme as the observed
    % value that still gives p <= Alpha (small tolerance for Alpha*(B+1)).
    allowed = floor(options.Alpha * (B + 1) + 1e-9) - 1;
    critical = NaN;
    sortedNull = sort(nullScores);
    if allowed >= 0 && B > 0
        if direction == "maximize"
            critical = sortedNull(B - allowed);
        else
            critical = sortedNull(allowed + 1);
        end
    end

    bins = options.NumBins;
    if isempty(bins)
        bins = max(5, ceil(sqrt(B)));
    end
    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "wide", options.Visible);
    S = patworks.plotting.Style;
    graphics = struct();
    graphics.Histogram = histogram(ax, nullScores, bins, 'FaceColor', [0.62 0.64 0.66], ...
        'EdgeColor', [1 1 1], 'FaceAlpha', 1, 'DisplayName', "Permuted responses (null)");
    graphics.Observed = xline(ax, observed, '-', 'Color', [0.15 0.15 0.15], 'LineWidth', 2, ...
        'DisplayName', "Observed");
    handles = [graphics.Histogram; graphics.Observed];
    graphics.Critical = [];
    if isfinite(critical)
        coral = patworks.plotting.internal.colorRgb(S.ThresholdColor);
        graphics.Critical = xline(ax, critical, '--', 'Color', coral, 'LineWidth', 1.4, ...
            'DisplayName', sprintf("Critical value (α = %g)", options.Alpha));
        handles(end+1, 1) = graphics.Critical;
    end
    values = [nullScores; observed; critical];
    values = values(isfinite(values));
    low = min(values); high = max(values);
    span = high - low;
    if span <= 0
        span = max(abs(high), 1);
    end
    pad = 0.05 * span;
    xlim(ax, [min(low, graphics.Histogram.BinEdges(1)) - pad, ...
        max(high, graphics.Histogram.BinEdges(end)) + pad]);
    ylim(ax, [0, 1.08 * max([1, graphics.Histogram.Values])]);

    significant = pValue <= options.Alpha;
    card = ["Observed " + patworks.plot.internal.formatValue(observed); ...
        "p = " + patworks.plot.internal.formatValue(pValue) + "  (" + B + " permutations)"];
    if isfinite(critical)
        card(end+1, 1) = sprintf("Critical value %s at α = %g", ...
            patworks.plot.internal.formatValue(critical), options.Alpha);
    else
        card(end+1, 1) = sprintf("p cannot reach %g with %d permutations", options.Alpha, B);
    end
    graphics.Metrics = patworks.plot.internal.card(ax, card);
    graphics.Legend = patworks.plotting.internal.enableInteractiveLegend(ax, handles, ...
        get(handles, 'DisplayName'), ...
        'Location', patworks.plot.internal.legendCorner(ax, graphics.Metrics));

    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        better = "higher is better";
        if direction == "minimize"
            better = "lower is better";
        end
        subtitleText = sprintf("%d permutations  ·  %s", B, better);
        if isfield(result, 'NumExchangeabilityBlocks') && result.NumExchangeabilityBlocks > 1
            subtitleText = subtitleText + sprintf("  ·  %d exchangeability blocks", ...
                result.NumExchangeabilityBlocks);
        end
    end
    patworks.plot.internal.finish(ax, options.Title, subtitleText, options.StatisticLabel, ...
        "Permutations (count)");

    edges = graphics.Histogram.BinEdges(:);
    data = table(edges(1:end-1), edges(2:end), graphics.Histogram.Values(:), ...
        'VariableNames', {'BinLow', 'BinHigh', 'Count'});
    info = struct('Observed', observed, 'PValue', pValue, 'NumPermutations', B, ...
        'Direction', direction, 'Alpha', options.Alpha, 'CriticalValue', critical, ...
        'Significant', significant, 'NullStatistics', nullScores);
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end
