function h = distances(model, data, options)
    %distances - Plot Hotelling T², Q residual or Cook's distance per sample
    %   H = patworks.plot.distances(MODEL,D) draws one bar per sample of the
    %   SpectralData D with its Hotelling T² for MODEL (a fitted PCA, PLS or
    %   pipeline ending in one) and the limit as a coral dashed line. The
    %   samples furthest above the limit are labelled with their SampleID.
    %   It answers: which individual samples exceed the limit, and by how
    %   much?
    %
    %   Statistic selects what is drawn:
    %       "t2"    - Hotelling T² (patworks.outliers.HotellingT2, F limit)
    %       "q"     - Q residual (patworks.outliers.QResiduals,
    %                 Jackson-Mudholkar limit by default)
    %       "cooks" - Cook's distance of each calibration sample
    %                 (patworks.outliers.CooksDistance, 4/n screening line);
    %                 regression models only, and only the calibration set
    %                 the model was fitted on
    %   T² and Q limits are set on the Calibration data; by default the rows
    %   of D with Role "calibration", or all of D. For "cooks" those
    %   calibration rows (with their reference values) are the samples drawn.
    %
    %   Options:
    %       Statistic   - "t2" (default), "q" or "cooks"
    %       Calibration - SpectralData or matrix that sets the limits
    %       Confidence  - T²/Q limit level (default 0.95)
    %       QLimitMethod - "jackson-mudholkar" (default), "chi-square" or "percentile"
    %       ColorBy     - response name, Samples column, "role" or vector
    %       NumLabels   - label this many samples above the limit (default 5)
    %       Response    - response for Cook's distance, by column or name (default 1)
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per bar (SampleID, RowNumber, Value, OutsideLimit,
    %   and Color, ColorMissing with ColorBy; samples with a missing ColorBy
    %   value are drawn in grey). H.Info holds Statistic, Limit, LimitMethod,
    %   NumOutside and LimitReference. The T² limit is the limit for new
    %   samples, A(n²-1)/(n(n-A))·F^-1(Confidence; A, n-A)
    %   (patworks.outliers.HotellingT2 PredictionLimit), for every bar:
    %   calibration rows have a lower limit (CalibrationLimit), which
    %   sampleDiagnostics and the inspectors use for them
    %   (docs/DIAGNOSTICS.md).
    %
    %   To explore instead (step through components, click a sample to mark
    %   it in every view, plot any two diagnostics), use
    %   patworks.inspect(MODEL,D).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       model = fit(patworks.regression.PLS(NumComponents=4), cal);
    %       patworks.plot.distances(model, d, Statistic="q", ColorBy="role");
    %       patworks.plot.distances(model, cal, Statistic="cooks");
    %
    %   See also patworks.plot.outlierMap, patworks.plot.contributions,
    %       patworks.inspect
    arguments
        model
        data
        options.Statistic (1,1) string {mustBeMember(options.Statistic, ["t2","q","cooks"])} = "t2"
        options.Calibration = []
        options.Confidence (1,1) double {mustBeGreaterThan(options.Confidence, 0), ...
            mustBeLessThan(options.Confidence, 1)} = 0.95
        options.QLimitMethod (1,1) string {mustBeMember(options.QLimitMethod, ...
            ["jackson-mudholkar","chi-square","percentile"])} = "jackson-mudholkar"
        options.ColorBy = []
        options.NumLabels (1,1) double {mustBeInteger, mustBeNonnegative} = 5
        options.Response {patworks.plot.internal.mustBeResponse} = 1
        options.Title (1,1) string = missing
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    d = patworks.plot.internal.asData(data);
    full = d;
    [reference, referenceText] = patworks.plot.internal.bReference(d, options.Calibration);
    rows = (1:d.NumSamples).';
    level = patworks.plot.internal.formatValue(100 * options.Confidence) + " %";
    switch options.Statistic
        case "cooks"
            [d, rows] = calibrationRows(d, options.Calibration);
            r = patworks.plot.internal.responseIndex(options.Response, d);
            if d.NumResponses < r || any(~isfinite(d.Y(:, r)))
                error('patworks:plot:NoReference', ...
                    'Cook''s distance needs the calibration reference values of response %d.', r);
            end
            cooks = patworks.outliers.CooksDistance(model);
            cooks = cooks.fit(d.X, d.Y, Metadata=d.metadata());
            values = patworks.plot.internal.bResponseColumn(cooks.Statistics.CooksDistance, d, r, ...
                strings(1, 0), "Cook''s distance");
            limit = cooks.CriticalValue;
            limitMethod = "4/n screening heuristic";
            limitText = "4/n";
            titleText = "Cook's distance";
            yText = "Cook's distance (dimensionless)";
            referenceText = "the plotted calibration samples (n = " + d.NumSamples + ")";
        otherwise
            stats = patworks.plot.internal.bOutlierStats(model, d, reference, ...
                options.Confidence, options.QLimitMethod);
            if options.Statistic == "t2"
                values = stats.T2; limit = stats.T2Limit;
                limitMethod = "F distribution, " + level;
                limitText = "T² " + level;
                titleText = "Hotelling T²";
                yText = sprintf("Hotelling T² (%d %s, dimensionless)", stats.NumComponents, ...
                    stats.ComponentWord);
            else
                values = stats.Q; limit = stats.QLimit;
                limitMethod = options.QLimitMethod + ", " + level;
                limitText = "Q " + level;
                titleText = "Q residuals";
                yText = "Q residual (sum of squares, model-input units²)";
            end
    end
    titleText = string(titleText);
    if ~ismissing(options.Title)
        titleText = options.Title;
    end
    above = values > limit;

    if options.Statistic == "cooks" && ~isempty(options.Calibration)
        spec = patworks.plot.internal.colorSpec(d, options.ColorBy);   % the Calibration data
    else
        % ColorBy refers to the rows of the data given; keep the drawn ones.
        spec = patworks.plot.internal.colorSpec(full, options.ColorBy);
        spec = patworks.plot.internal.subsetSpec(spec, rows);
    end
    position = (1:d.NumSamples).';
    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "wide", options.Visible);
    S = patworks.plotting.Style;
    graphics = struct();
    [graphics.Bars, legendLabels, graphics.Colorbar] = drawBars(ax, position, values, spec, d.SampleID);
    coral = patworks.plotting.internal.colorRgb(S.ThresholdColor);
    graphics.Limit = yline(ax, limit, '--', limitText, 'Color', coral, 'LineWidth', 1.2, ...
        'LabelHorizontalAlignment', 'right', 'HandleVisibility', 'off');
    graphics.Labels = patworks.plot.internal.bLabelTop(ax, position, values, d.SampleID, ...
        values / limit - 1, options.NumLabels);
    xlim(ax, [0.4, d.NumSamples + 0.6]);
    ylim(ax, [0, 1.1 * max([values(isfinite(values)); limit])]);

    graphics.Legend = [];
    if numel(legendLabels) > 1
        graphics.Legend = patworks.plotting.internal.enableInteractiveLegend(ax, ...
            graphics.Bars, cellstr(legendLabels), 'Location', 'northwest');
    end
    subtitleText = patworks.plot.internal.bSubtitle(options.Subtitle, model, d);
    patworks.plot.internal.finish(ax, titleText, subtitleText, "Sample (row order)", yText);

    data = table(string(d.SampleID), rows, values, above, ...
        'VariableNames', {'SampleID', 'RowNumber', 'Value', 'OutsideLimit'});
    data = patworks.plot.internal.addColorColumns(data, spec);
    info = struct('Statistic', options.Statistic, 'Limit', limit, 'LimitMethod', limitMethod, ...
        'NumOutside', nnz(above), 'LimitReference', referenceText);
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end

function [d, rows] = calibrationRows(d, calibration)
    % Cook's distance is defined only for the calibration set itself.
    rows = (1:d.NumSamples).';
    if ~isempty(calibration)
        d = patworks.plot.internal.asData(calibration);
        rows = (1:d.NumSamples).';
    elseif ismember('Role', d.Samples.Properties.VariableNames) && ...
            any(lower(string(d.Samples.Role)) == "calibration")
        rows = find(lower(string(d.Samples.Role)) == "calibration");
        d = d.rows(rows);
    end
end

function [handles, labels, scale] = drawBars(ax, position, values, spec, ids)
    % One bar series per group on a shared x so bar widths stay equal.
    handles = gobjects(0, 1);
    labels = strings(0, 1);
    scale = [];
    ids = string(ids);
    if spec.Kind == "categorical"
        extra = 0;
        names = patworks.plot.internal.groupNames(spec.Groups, spec.Label);
        for k = 1:numel(spec.Groups)
            % The palette position counts empty groups too (as drawPoints).
            index = extra + 1;
            if ~patworks.plot.internal.isStandardRole(spec.Groups(k))
                extra = extra + 1;
            end
            mask = spec.Values == spec.Groups(k);   % missing values form the "(missing)" group
            if ~any(mask)
                continue
            end
            color = patworks.plot.internal.roleStyle(spec.Groups(k), index, spec.Groups);
            shown = values;
            shown(~mask) = NaN;
            b = bar(ax, position, shown, 0.8, 'FaceColor', color, 'EdgeColor', 'none', ...
                'DisplayName', names(k));
            patworks.plotting.internal.attachDataTips(b, {"Sample", ids}, XLabel="Row", YLabel="Value");
            handles(end+1, 1) = b; %#ok<AGROW>
            labels(end+1, 1) = names(k); %#ok<AGROW>
        end
    elseif spec.Kind == "continuous"
        b = bar(ax, position, values, 0.8, 'FaceColor', 'flat', 'EdgeColor', 'none');
        map = patworks.plotting.internal.colorMap('viridis');
        low = min(spec.Values); high = max(spec.Values);
        index = ones(numel(values), 1);
        if high > low
            index = round(1 + (spec.Values - low) / (high - low) * (size(map, 1) - 1));
        end
        index(~isfinite(spec.Values)) = NaN;   % also when all present values are equal
        missingRows = ~isfinite(index);
        index(missingRows) = 1;
        colors = map(index, :);
        colors(missingRows, :) = repmat(patworks.plot.internal.missingColor(), nnz(missingRows), 1);
        b.CData = colors;
        colormap(ax, map);
        if high > low
            clim(ax, [low high]);
        end
        scale = colorbar(ax);
        scale.Label.String = spec.Label;
        scale.Label.Interpreter = 'none';
        scale.FontSize = patworks.plotting.Style.ColorbarFontSize;
        patworks.plotting.internal.attachDataTips(b, {"Sample", ids}, XLabel="Row", YLabel="Value");
        handles = b;
    else
        color = patworks.plot.internal.roleStyle("calibration", 1);
        handles = bar(ax, position, values, 0.8, 'FaceColor', color, 'EdgeColor', 'none');
        patworks.plotting.internal.attachDataTips(handles, {"Sample", ids}, XLabel="Row", YLabel="Value");
    end
end
