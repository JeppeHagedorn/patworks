function h = predicted(model, data, more, options)
    %predicted - Plot predicted against reference values
    %   H = patworks.plot.predicted(MODEL,D) predicts the SpectralData D with
    %   MODEL and plots prediction against reference, with the 1:1 line and
    %   a metrics card per set: RMSE, SEP and bias on the first line, R²,
    %   slope and Syx on the second (patworks.regression.internal.
    %   predictionMetrics; errors in the response units).
    %
    %   H = patworks.plot.predicted(MODEL,CAL,TEST) overlays two sets, for
    %   example calibration and an external test set. Sets are named by
    %   their Samples.Role (calibration -> RMSEC, test -> RMSEP).
    %
    %   H = patworks.plot.predicted(P,D) plots precomputed predictions P
    %   (one row per sample of D) instead of predicting with a model, and
    %   Predictions={[], P} supplies them per set. Typical use, calibration
    %   with its cross-validated predictions:
    %       cv = patworks.modelSelection.crossValidate(template, cal.X, cal.Y, Splits=s);
    %       patworks.plot.predicted(model, cal, cal, ...
    %           Predictions={[], cv.OutOfFoldPredictions}, ...
    %           Names=["calibration" "cross-validation"]);   % RMSEC and RMSECV
    %
    %   Rows without a reference value (NaN) are left out, and the subtitle
    %   then says how many are drawn ("22 of 30 with reference"). A statistic that
    %   is not defined for a set reads "n/a" on the card (and is NaN in
    %   H.Info.Metrics): SEP, R², slope and Syx of one sample, Syx of two,
    %   slope and Syx of a constant reference.
    %
    %   The prediction column for Response is matched to the data by name
    %   when the predictions carry response names (a table of predictions),
    %   else by position; a model with fewer response columns than Response
    %   errors (patworks:plot:ResponseMismatch) rather than plotting another
    %   response.
    %
    %   Options:
    %       Response - which response to plot, by column or name (default 1)
    %       Metrics  - "full" (default; two lines per set), "compact" (RMSE,
    %                  R², bias on one line) or "none". The card is
    %                  transparent and placed in the emptiest corner; all
    %                  numbers are also in H.Info.Metrics. A bias below
    %                  1e-12 times the largest absolute reference value is
    %                  rounding error and reads 0 on the card.
    %       Names    - names for the sets (default: role, or "Set 1", "Set 2");
    %                  "cross-validation" or "cv" labels the error RMSECV
    %       Predictions - cell with precomputed predictions per set ([] =
    %                  predict that set with MODEL)
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per sample (Set, SampleID, Reference, Predicted,
    %   Residual); H.Info.Metrics has one row per set with N, RMSE, SEP,
    %   Bias, R2, Slope, Intercept, Syx, RPDLabel (RPDC, RPDCV, RPDP),
    %   ReferenceSD and RPD = ReferenceSD / RMSE (SD/RMSE; the "full" card
    %   shows it as "RPDP (SD/RMSE)").
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       model = fit(patworks.regression.PLS(NumComponents=4), d.role("calibration"));
    %       patworks.plot.predicted(model, d.role("calibration"), d.role("test"));
    %
    %   See also patworks.plot.residuals, patworks.plot.blandAltman
    arguments
        model
        data
        more = []
        options.Response {patworks.plot.internal.mustBeResponse} = 1
        options.Metrics (1,1) string {mustBeMember(options.Metrics, ["full","compact","none"])} = "full"
        options.Names (1,:) string = strings(1, 0)
        options.Predictions cell = {}
        options.Title (1,1) string = "Predicted vs reference"
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    sets = {patworks.plot.internal.asData(data)};
    if ~isempty(more)
        sets{end+1} = patworks.plot.internal.asData(more);
    end
    r = patworks.plot.internal.responseIndex(options.Response, sets{1});
    names = strings(1, numel(sets));
    for k = 1:numel(sets)
        if sets{k}.NumResponses < r
            error('patworks:plot:NoReference', ...
                'Set %d has no reference values for response %d.', k, r);
        end
        names(k) = setName(sets{k}, k, options.Names);
    end
    metricNames = arrayfun(@metricName, names);
    if numel(unique(names)) < numel(names)
        % Two sets of the same role: number them, or every point would be
        % drawn in both series and the legend would repeat one name.
        names = names + " (" + string(1:numel(names)) + ")";
    end

    rows = cell(numel(sets), 1);
    referenceSD = nan(numel(sets),1);
    ratios = nan(numel(sets),1);
    [used, total] = deal(zeros(1, numel(sets)));   % samples drawn and given, per set
    metrics = table('Size', [0 10], 'VariableTypes', ["string","string", repmat("double", 1, 8)], ...
        'VariableNames', ["Set","Metric","N","RMSE","SEP","Bias","R2","Slope","Intercept","Syx"]);
    for k = 1:numel(sets)
        d = sets{k};
        source = model;
        if numel(options.Predictions) >= k && ~isempty(options.Predictions{k})
            source = options.Predictions{k};
        elseif isnumeric(model) && k > 1
            error('patworks:plot:NoModel', ...
                'MODEL holds predictions for the first set only; pass the others in Predictions.');
        end
        prediction = patworks.plot.internal.bPredict(source, d, r);
        reference = d.Y(:, r);
        keep = isfinite(reference) & isfinite(prediction);
        if ~any(keep)
            error('patworks:plot:NoReference', ...
                'Set %d has no sample with both a reference value and a prediction.', k);
        end
        used(k) = nnz(keep);
        total(k) = d.NumSamples;
        residual = prediction - reference;
        rows{k} = table(repmat(names(k), nnz(keep), 1), string(d.SampleID(keep)), reference(keep), ...
            prediction(keep), residual(keep), ...
            'VariableNames', {'Set','SampleID','Reference','Predicted','Residual'});
        s = patworks.regression.internal.predictionMetrics(reference(keep), prediction(keep));
        referenceSD(k) = s.ReferenceSD;
        ratios(k) = s.RPD;
        metrics(end+1, :) = {names(k), metricNames(k), s.NumSamples, s.RMSE, s.SEP, ...
            s.Bias, s.R2, s.Slope, s.Intercept, s.Syx}; %#ok<AGROW>
    end
    metrics.RPDLabel = replace(metrics.Metric,"RMSE","RPD");
    metrics.ReferenceSD = referenceSD;
    metrics.RPD = ratios;
    data = vertcat(rows{:});

    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "square", options.Visible);
    S = patworks.plotting.Style;
    first = sets{1};
    units = first.ResponseUnits(r);
    responseText = first.responseLabel(r);

    limits = [min([data.Reference; data.Predicted]), max([data.Reference; data.Predicted])];
    spread = diff(limits);
    if spread <= 0
        % One sample predicted exactly: any window around the point will do.
        spread = max(abs(limits(1)), 1);
    end
    pad = 0.05 * spread;
    limits = limits + [-pad pad];
    graphics = struct();
    graphics.Identity = plot(ax, limits, limits, ':', 'Color', S.ReferenceColor, ...
        'LineWidth', 1.0, 'HandleVisibility', 'off');
    spec = struct('Kind', "categorical", 'Values', data.Set, 'Groups', names(:), 'Label', "Set");
    [graphics.Points, legendLabels] = patworks.plot.internal.drawPoints(ax, data.Reference, ...
        data.Predicted, spec, data.SampleID, XLabel="Reference", YLabel="Predicted");
    xlim(ax, limits); ylim(ax, limits);
    daspect(ax, [1 1 1]);

    graphics.Legend = [];
    if numel(legendLabels) > 1
        graphics.Legend = patworks.plotting.internal.enableInteractiveLegend(ax, ...
            graphics.Points, cellstr(legendLabels), 'Location', 'northwest');
    end
    graphics.Metrics = gobjects(0);
    card = metricsCard(metrics, units, options.Metrics, max(abs(data.Reference)));
    if ~isempty(card)
        graphics.Metrics = patworks.plot.internal.card(ax, card);
    end
    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        parts = [patworks.plot.internal.describeModel(model), first.Name];
        if any(used < total)
            counts = used + " of " + total;
            if numel(sets) > 1
                counts = names + " " + counts;
            end
            parts(end+1) = strjoin(counts, ", ") + " with reference";
        end
        subtitleText = strjoin(parts(strlength(parts) > 0), "  ·  ");
    end
    patworks.plot.internal.finish(ax, options.Title, subtitleText, ...
        "Reference " + responseText, "Predicted " + responseText);
    info = struct('Metrics', metrics, 'Limits', limits, 'Response', r);
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end

function card = metricsCard(metrics, units, style, responseScale)
    % Full: two lines per set (two sets stay within four lines). Compact: one.
    card = strings(0, 1);
    if style == "none"
        return
    end
    % A bias that is zero up to rounding error (calibration set of a model
    % with an intercept) reads 0 on the card; H.Info.Metrics keeps the value.
    metrics.Bias(abs(metrics.Bias) < 1e-12 * responseScale) = 0;
    % A statistic that is not defined for the set (slope and Syx of one
    % sample, slope of a constant reference) reads "n/a" without a unit.
    fmt = @(v) patworks.plot.internal.formatValue(v);
    withUnits = @(v) fmt(v) + unitSuffix(units, v);
    for k = 1:height(metrics)
        if style == "compact"
            card(end+1, 1) = sprintf("%s %s  ·  R² %s  ·  Bias %s", metrics.Metric(k), ...
                withUnits(metrics.RMSE(k)), fmt(metrics.R2(k)), withUnits(metrics.Bias(k))); %#ok<AGROW>
        else
            card(end+1, 1) = sprintf("%s %s  ·  SEP %s  ·  Bias %s", metrics.Metric(k), ...
                withUnits(metrics.RMSE(k)), withUnits(metrics.SEP(k)), withUnits(metrics.Bias(k))); %#ok<AGROW>
            card(end+1, 1) = sprintf("   R² %s  ·  Slope %s  ·  Syx %s  ·  %s (SD/RMSE) %s", fmt(metrics.R2(k)), ...
                fmt(metrics.Slope(k)), withUnits(metrics.Syx(k)), metrics.RPDLabel(k), fmt(metrics.RPD(k))); %#ok<AGROW>
        end
    end
end

function text = unitSuffix(units, value)
    text = "";
    if isfinite(value) && strlength(units) > 0
        text = " " + units;
    end
end

function name = setName(d, k, supplied)
    if numel(supplied) >= k
        name = supplied(k);
    elseif ismember('Role', d.Samples.Properties.VariableNames) && ...
            isscalar(unique(string(d.Samples.Role)))
        name = string(d.Samples.Role(1));
    else
        name = "Set " + string(k);
    end
end

function name = metricName(setName)
    switch lower(setName)
        case {"calibration", "train", "training", "cal"}
            name = "RMSEC";
        case {"test", "prediction", "external"}
            name = "RMSEP";
        case {"validation", "val"}
            name = "RMSEV";
        case {"cv", "cross-validation", "crossvalidation"}
            name = "RMSECV";
        otherwise
            name = "RMSE";
    end
end
