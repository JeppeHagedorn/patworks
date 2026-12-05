function h = comparison(result, options)
    %comparison - Plot a paired comparison of two models' prediction errors
    %   H = patworks.plot.comparison(RESULT) answers "is model B really
    %   better than model A on the same samples?" for a result of
    %   patworks.metrics.pairedModelComparison. Each paired held-out
    %   prediction is one point at (|error A|, |error B|); points below the
    %   grey dotted 1:1 line favour B. The card reports both RMSEs, the
    %   difference (B minus A) and, when the result was bootstrapped, its
    %   confidence interval.
    %
    %   View="groups" instead shows the RMSE difference per batch,
    %   specimen or CV split (bars left of zero favour B).
    %
    %   Options:
    %       Response - response name (default the first in RESULT.Summary)
    %       View     - "errors" (default) or "groups"
    %       Level    - grouping for View="groups": "auto" (batch, then
    %                  specimen, then split), "batch", "specimen" or "split"
    %       Units    - response units, e.g. "mg", added to the labels
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per included pair (View="errors": SampleID,
    %   Split, Observed, ErrorA, ErrorB) or per group (View="groups":
    %   Group, Pairs, RMSE_A, RMSE_B, DeltaRMSE). H.Info holds the summary
    %   numbers taken from RESULT.Summary and RESULT.Intervals.
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       folds = mod((0:cal.NumSamples-1).', 5) + 1;
    %       a = patworks.modelSelection.crossValidate(patworks.regression.PLS(NumComponents=3), ...
    %           cal.X, cal.Y, FoldIDs=folds);
    %       b = patworks.modelSelection.crossValidate(patworks.regression.PLS(NumComponents=5), ...
    %           cal.X, cal.Y, FoldIDs=folds);
    %       r = patworks.metrics.pairedModelComparison(a, b, ModelNames=["3 LV","5 LV"]);
    %       patworks.plot.comparison(r, Units="%");
    %
    %   See also patworks.metrics.pairedModelComparison, patworks.plot.predicted
    arguments
        result (1,1) struct
        options.Response (1,1) string = missing
        options.View (1,1) string {mustBeMember(options.View, ["errors","groups"])} = "errors"
        options.Level (1,1) string {mustBeMember(options.Level, ["auto","batch","specimen","split"])} = "auto"
        options.Units (1,1) string = ""
        options.Title (1,1) string = missing
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible (1,1) string = "on"
    end
    if ~all(isfield(result, {'Appearances','Summary','ModelNames'}))
        error('patworks:plot:ComparisonResult', ...
            'Supply a result returned by patworks.metrics.pairedModelComparison.');
    end
    response = options.Response;
    if ismissing(response)
        response = string(result.Summary.Response(1));
    end
    summary = result.Summary(string(result.Summary.Response) == response, :);
    rows = result.Appearances(string(result.Appearances.Response) == response & ...
        result.Appearances.Included, :);
    if isempty(summary) || isempty(rows)
        error('patworks:plot:ComparisonResponse', 'Response "%s" has no usable paired predictions.', response);
    end
    names = string(result.ModelNames);
    unitSuffix = "";
    if strlength(options.Units) > 0
        unitSuffix = " (" + options.Units + ")";
    end

    info = struct('Response', response, 'ModelNames', names, 'Pairs', summary.Pairs(1), ...
        'RMSE_A', summary.RMSE_A(1), 'RMSE_B', summary.RMSE_B(1), ...
        'DeltaRMSE', summary.DeltaRMSE(1), 'DeltaRMSELower', NaN, 'DeltaRMSEUpper', NaN, ...
        'View', options.View);
    if isfield(result, 'Intervals') && istable(result.Intervals) && height(result.Intervals) > 0
        hit = string(result.Intervals.Response) == response & string(result.Intervals.Metric) == "DeltaRMSE";
        if any(hit)
            info.DeltaRMSELower = result.Intervals.Lower(find(hit, 1));
            info.DeltaRMSEUpper = result.Intervals.Upper(find(hit, 1));
        end
    end

    S = patworks.plotting.Style;
    tab10 = patworks.plotting.internal.colorMap('tab10');
    graphics = struct();
    if options.View == "errors"
        [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "square", options.Visible);
        errorA = abs(rows.PredictionA - rows.Observed);
        errorB = abs(rows.PredictionB - rows.Observed);
        bound = max([errorA; errorB; eps]);
        limits = [0, 1.05 * bound];
        graphics.Identity = plot(ax, limits, limits, ':', 'Color', S.ReferenceColor, ...
            'LineWidth', 1.0, 'HandleVisibility', 'off');
        spec = struct('Kind', "none", 'Values', [], 'Groups', strings(0, 1), 'Label', "");
        xText = names(1) + " absolute error" + unitSuffix;
        yText = names(2) + " absolute error" + unitSuffix;
        ids = string(rows.SampleID);
        graphics.Points = patworks.plot.internal.drawPoints(ax, errorA, errorB, spec, ids, ...
            XLabel=xText, YLabel=yText);
        xlim(ax, limits); ylim(ax, limits);
        daspect(ax, [1 1 1]);
        split = rows.Split;
        data = table(ids, split, rows.Observed, errorA, errorB, ...
            'VariableNames', {'SampleID','Split','Observed','ErrorA','ErrorB'});
        info.FractionBetterB = mean(errorB < errorA);
        cardLocation = "southeast";
    else
        [labels, pairs, rmseA, rmseB, level] = groupRows(result, rows, response, options.Level);
        delta = rmseB - rmseA;
        [delta, order] = sort(delta);
        labels = labels(order); pairs = pairs(order); rmseA = rmseA(order); rmseB = rmseB(order);
        [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "wide", options.Visible);
        position = (1:numel(delta)).';
        colors = repmat(tab10(1, :), numel(delta), 1);   % B better
        colors(delta > 0, :) = repmat(tab10(2, :), nnz(delta > 0), 1);   % A better
        graphics.Bars = barh(ax, position, delta, 0.65, 'FaceColor', 'flat', 'EdgeColor', 'none');
        graphics.Bars.CData = colors;
        graphics.Zero = xline(ax, 0, ':', 'Color', S.ZeroLineColor, 'HandleVisibility', 'off');
        patworks.plotting.internal.attachDataTips(graphics.Bars, ...
            {char(level), labels; 'Pairs', pairs}, XLabel="Position", YLabel="ΔRMSE");
        ticks = unique(round(linspace(1, numel(labels), min(12, numel(labels)))));
        yticks(ax, ticks); yticklabels(ax, labels(ticks));
        ax.TickLabelInterpreter = 'none';
        ylim(ax, [0.4, numel(labels) + 0.6]);
        xText = "RMSE difference, " + names(2) + " minus " + names(1) + unitSuffix;
        yText = upper(extractBefore(level, 2)) + extractAfter(level, 1);
        data = table(labels, pairs, rmseA, rmseB, delta, ...
            'VariableNames', {'Group','Pairs','RMSE_A','RMSE_B','DeltaRMSE'});
        info.Level = level;
        info.NumGroupsBetterB = nnz(delta < 0);
        cardLocation = "southeast";
        if nnz(delta > 0) > nnz(delta < 0)
            cardLocation = "northwest";   % keep the card clear of the longest bars
        end
    end

    card = sprintf("RMSE %s %s  ·  %s %s", names(1), withUnits(info.RMSE_A, options.Units), ...
        names(2), withUnits(info.RMSE_B, options.Units));
    deltaText = "ΔRMSE " + signed(info.DeltaRMSE);
    if isfinite(info.DeltaRMSELower)
        deltaText = deltaText + sprintf("  [%s, %s]", patworks.plot.internal.formatValue(info.DeltaRMSELower), ...
            patworks.plot.internal.formatValue(info.DeltaRMSEUpper));
    end
    card(end+1, 1) = deltaText + "  ·  n = " + string(info.Pairs);
    graphics.Metrics = patworks.plotting.internal.metricsBox(ax, card, Location=cardLocation);
    graphics.Legend = [];

    titleText = options.Title;
    if ismissing(titleText)
        if options.View == "errors"
            titleText = "Paired prediction errors";
        else
            titleText = "Change in prediction error";
        end
    end
    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        subtitleText = names(2) + " vs " + names(1) + "  ·  " + response;
        if isfield(result, 'Source')
            subtitleText = subtitleText + "  ·  " + string(result.Source);
        end
    end
    patworks.plot.internal.finish(ax, titleText, subtitleText, xText, yText);
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end

function [labels, pairs, rmseA, rmseB, level] = groupRows(result, rows, response, level)
    if level == "auto"
        if isfield(result, 'ByBatch') && height(result.ByBatch) > 0
            level = "batch";
        elseif isfield(result, 'BySpecimen') && height(result.BySpecimen) > 0
            level = "specimen";
        else
            level = "split";
        end
    end
    switch level
        case {"batch", "specimen"}
            if level == "batch"
                field = 'ByBatch'; id = 'Batch';
            else
                field = 'BySpecimen'; id = 'SpecimenID';
            end
            if ~isfield(result, field) || height(result.(field)) == 0
                error('patworks:plot:ComparisonGroups', 'The result has no %s identifiers.', level);
            end
            t = result.(field);
            t = t(string(t.Response) == response & t.Pairs > 0, :);
            labels = string(t.(id));
            pairs = t.Pairs;
            rmseA = t.RMSE_A;
            rmseB = t.RMSE_B;
        otherwise
            [splits, ~, code] = unique(rows.Split, 'stable');
            labels = "Split " + string(splits);
            weight = rows.Weight;
            total = accumarray(code, weight);
            rmseA = sqrt(accumarray(code, weight .* (rows.PredictionA - rows.Observed).^2) ./ total);
            rmseB = sqrt(accumarray(code, weight .* (rows.PredictionB - rows.Observed).^2) ./ total);
            pairs = accumarray(code, 1);
    end
end

function text = withUnits(value, units)
    text = patworks.plot.internal.formatValue(value);
    if strlength(units) > 0
        text = text + " " + units;
    end
end

function text = signed(value)
    text = patworks.plot.internal.formatValue(value);
    if value > 0
        text = "+" + text;
    end
end
