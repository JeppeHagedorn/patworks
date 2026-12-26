function h = intervals(model, data, options)
    %intervals - Plot prediction intervals against reference values
    %   H = patworks.plot.intervals(MODEL,D) draws, for each sample of the
    %   SpectralData D sorted by its reference value, the prediction with
    %   its prediction interval as an error bar, against the reference,
    %   with the grey dotted 1:1 line. MODEL is a fitted model with
    %   predictInterval, such as patworks.regression.SplitConformalRegressor.
    %   Samples whose interval misses the reference are marked. A metrics
    %   card reports the empirical coverage against the nominal level and
    %   the mean interval width. It answers: are the intervals honest
    %   (coverage close to nominal) and are they narrow enough to be useful?
    %
    %   H = patworks.plot.intervals(MODEL,D,Lower=L,Upper=U) uses explicit
    %   interval limits (e.g. from a bootstrap), one per sample of D, around
    %   the predictions of any fitted regressor MODEL.
    %
    %   Rows without a reference value (NaN) are left out.
    %
    %   Options:
    %       Lower, Upper - explicit interval limits (n-by-1, response units)
    %       Coverage     - nominal coverage; passed to predictInterval when
    %                      the model has one (default: the model's own), and
    %                      reported for explicit limits (default NaN)
    %       Response     - which response, by column or name (default 1)
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per sample sorted by reference (SampleID,
    %   Reference, Predicted, Lower, Upper, Width, Covered). H.Info holds N,
    %   Coverage (empirical), NominalCoverage, MeanWidth, NumMissed and
    %   Source ("model" or "explicit").
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       conformal = patworks.regression.SplitConformalRegressor( ...
    %           patworks.regression.PLS(NumComponents=4), Coverage=0.9);
    %       cal = d.role("calibration");
    %       conformal = conformal.fit(cal.X, cal.Y);
    %       patworks.plot.intervals(conformal, d.role("test"));
    %
    %   See also patworks.regression.SplitConformalRegressor, patworks.plot.predicted
    arguments
        model
        data
        options.Lower double = []
        options.Upper double = []
        options.Coverage double = []
        options.Response {patworks.plot.internal.mustBeResponse} = 1
        options.Title (1,1) string = "Prediction intervals"
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    d = patworks.plot.internal.asData(data);
    r = patworks.plot.internal.responseIndex(options.Response, d);
    n = d.NumSamples;
    if d.NumResponses < r
        error('patworks:plot:NoReference', 'The data have no reference values for response %d.', r);
    end
    if xor(isempty(options.Lower), isempty(options.Upper))
        error('patworks:plot:Intervals', 'Supply both Lower and Upper, or neither.');
    end
    if ~isempty(options.Coverage) && (~isscalar(options.Coverage) || ...
            ~(options.Coverage > 0 && options.Coverage < 1))
        error('patworks:plot:Intervals', 'Coverage must be a scalar between 0 and 1.');
    end
    if ~isempty(options.Lower)
        if numel(options.Lower) ~= n || numel(options.Upper) ~= n
            error('patworks:plot:Intervals', 'Lower and Upper need one value per sample (%d).', n);
        end
        prediction = patworks.plot.internal.bPredict(model, d, r);
        lower = reshape(double(options.Lower), [], 1);
        upper = reshape(double(options.Upper), [], 1);
        nominal = NaN;
        if ~isempty(options.Coverage)
            nominal = options.Coverage;
        end
        source = "explicit";
    elseif ismethod(model, 'predictInterval')
        args = {'Metadata', d.metadata()};
        if ~isempty(options.Coverage)
            args = [args, {'Coverage', options.Coverage}];
        end
        [lower, upper, prediction, details] = model.predictInterval(d.X, args{:});
        [prediction, column] = patworks.plot.internal.bResponseColumn(double(prediction), d, r);
        lower = lower(:, column);
        upper = upper(:, column);
        nominal = details.Coverage;
        source = "model";
    else
        error('patworks:plot:Intervals', ['The model has no predictInterval method; ' ...
            'supply Lower and Upper, or use patworks.regression.SplitConformalRegressor.']);
    end
    if any(lower > upper)
        error('patworks:plot:Intervals', 'Lower must not exceed Upper.');
    end
    reference = d.Y(:, r);
    keep = find(isfinite(reference) & isfinite(prediction));
    if isempty(keep)
        error('patworks:plot:NoReference', 'No sample has both a reference value and a prediction.');
    end
    [~, byReference] = sort(reference(keep));
    keep = keep(byReference);
    reference = reference(keep); prediction = prediction(keep);
    lower = lower(keep); upper = upper(keep);
    width = upper - lower;
    covered = reference >= lower & reference <= upper;
    ids = d.SampleID(keep);
    count = numel(keep);
    coverage = mean(covered);
    meanWidth = mean(width(isfinite(width)));

    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "square", options.Visible);
    S = patworks.plotting.Style;
    finiteValues = [reference; prediction; lower(isfinite(lower)); upper(isfinite(upper))];
    limits = [min(finiteValues), max(finiteValues)];
    pad = 0.05 * max(diff(limits), eps);
    limits = limits + [-pad pad];
    graphics = struct();
    graphics.Identity = plot(ax, limits, limits, ':', 'Color', S.ReferenceColor, ...
        'LineWidth', 1.0, 'HandleVisibility', 'off');
    [blue, circle] = patworks.plot.internal.roleStyle("calibration", 1);
    graphics.Intervals = errorbar(ax, reference, prediction, prediction - lower, upper - prediction, ...
        'LineStyle', 'none', 'Color', blue, 'LineWidth', 0.8, 'CapSize', 0, ...
        'Marker', circle, 'MarkerSize', 5, 'MarkerFaceColor', blue, 'MarkerEdgeColor', [1 1 1], ...
        'DisplayName', "Covered");
    patworks.plotting.internal.attachDataTips(graphics.Intervals, {"Sample", string(ids)}, ...
        XLabel="Reference", YLabel="Predicted");
    graphics.Missed = [];
    legendHandles = graphics.Intervals;
    legendLabels = "Covered";
    if any(~covered)
        missedColor = patworks.plot.internal.roleStyle("test", 1);
        graphics.Missed = scatter(ax, reference(~covered), prediction(~covered), S.MarkerSize, ...
            missedColor, 's', 'filled', 'MarkerEdgeColor', [1 1 1], 'DisplayName', "Outside interval");
        patworks.plotting.internal.attachDataTips(graphics.Missed, {"Sample", string(ids(~covered))}, ...
            XLabel="Reference", YLabel="Predicted");
        legendHandles(end+1, 1) = graphics.Missed;
        legendLabels(end+1, 1) = "Outside interval";
    end
    xlim(ax, limits); ylim(ax, limits);
    daspect(ax, [1 1 1]);

    units = d.ResponseUnits(r);
    coverageText = "Coverage " + patworks.plot.internal.formatValue(100 * coverage) + " %";
    if isfinite(nominal)
        coverageText = coverageText + " (nominal " + patworks.plot.internal.formatValue(100 * nominal) + " %)";
    end
    widthText = "Mean width " + patworks.plot.internal.formatValue(meanWidth);
    if strlength(units) > 0
        widthText = widthText + " " + units;
    end
    graphics.Metrics = patworks.plot.internal.card(ax, ...
        [coverageText; widthText + "  ·  n = " + count]);
    graphics.Legend = [];
    if numel(legendLabels) > 1
        graphics.Legend = patworks.plotting.internal.enableInteractiveLegend(ax, ...
            legendHandles, cellstr(legendLabels), ...
            'Location', patworks.plot.internal.legendCorner(ax, graphics.Metrics));
    end
    subtitleText = patworks.plot.internal.bSubtitle(options.Subtitle, model, d, count);
    responseText = d.responseLabel(r);
    patworks.plot.internal.finish(ax, options.Title, subtitleText, ...
        "Reference " + responseText, "Predicted " + responseText);

    data = table(string(ids), reference, prediction, lower, upper, width, covered, ...
        'VariableNames', {'SampleID', 'Reference', 'Predicted', 'Lower', 'Upper', 'Width', 'Covered'});
    info = struct('Response', r, 'N', count, 'Coverage', coverage, 'NominalCoverage', nominal, ...
        'MeanWidth', meanWidth, 'NumMissed', nnz(~covered), 'Source', source, 'AxisLimits', limits);
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end
