function h = predicted(model, data, more, options)
    %predicted - Plot predicted against reference values
    %   H = patworks.plot.predicted(MODEL,D) predicts the SpectralData D with
    %   MODEL and plots prediction against reference, with the 1:1 line and
    %   a metrics card (RMSE, R², bias, in the response units).
    %
    %   H = patworks.plot.predicted(MODEL,CAL,TEST) overlays two sets, for
    %   example calibration and an external test set. Sets are named by
    %   their Samples.Role (calibration -> RMSEC, test -> RMSEP).
    %
    %   Rows without a reference value (NaN) are left out.
    %
    %   Options:
    %       Response - which response to plot (default 1)
    %       Names    - names for the sets (default: role, or "Set 1", "Set 2")
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per sample (Set, SampleID, Reference, Predicted,
    %   Residual); H.Info.Metrics has one row per set.
    %
    %   Example:
    %       patworks.plot.predicted(model, d.role("calibration"), d.role("test"));
    %
    %   See also patworks.plot.residuals, patworks.plot.blandAltman
    arguments
        model
        data
        more = []
        options.Response (1,1) double {mustBeInteger, mustBePositive} = 1
        options.Names (1,:) string = strings(1, 0)
        options.Title (1,1) string = "Predicted vs reference"
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible (1,1) string = "on"
    end
    sets = {patworks.plot.internal.asData(data)};
    if ~isempty(more)
        sets{end+1} = patworks.plot.internal.asData(more);
    end
    r = options.Response;
    names = strings(1, numel(sets));
    for k = 1:numel(sets)
        if sets{k}.NumResponses < r
            error('patworks:plot:NoReference', ...
                'Set %d has no reference values for response %d.', k, r);
        end
        names(k) = setName(sets{k}, k, options.Names);
    end

    rows = cell(numel(sets), 1);
    metrics = table('Size', [0 6], 'VariableTypes', ["string","string","double","double","double","double"], ...
        'VariableNames', ["Set","Metric","N","RMSE","R2","Bias"]);
    for k = 1:numel(sets)
        d = sets{k};
        prediction = predict(model, d);
        reference = d.Y(:, r);
        prediction = prediction(:, min(r, size(prediction, 2)));
        keep = isfinite(reference) & isfinite(prediction);
        residual = prediction - reference;
        rows{k} = table(repmat(names(k), nnz(keep), 1), string(d.SampleID(keep)), reference(keep), ...
            prediction(keep), residual(keep), ...
            'VariableNames', {'Set','SampleID','Reference','Predicted','Residual'});
        e = residual(keep);
        ss = sum((reference(keep) - mean(reference(keep))).^2);
        metrics(end+1, :) = {names(k), metricName(names(k)), nnz(keep), sqrt(mean(e.^2)), ...
            1 - sum(e.^2) / ss, mean(e)}; %#ok<AGROW>
    end
    data = vertcat(rows{:});

    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "square", options.Visible);
    S = patworks.plotting.Style;
    first = sets{1};
    units = first.ResponseUnits(r);
    responseText = first.responseLabel(r);

    limits = [min([data.Reference; data.Predicted]), max([data.Reference; data.Predicted])];
    pad = 0.05 * max(diff(limits), eps);
    limits = limits + [-pad pad];
    graphics = struct();
    graphics.Identity = plot(ax, limits, limits, ':', 'Color', S.ReferenceColor, ...
        'LineWidth', 1.0, 'HandleVisibility', 'off');
    spec = struct('Kind', "categorical", 'Values', data.Set, 'Groups', names(:), 'Label', "Set");
    [graphics.Points, legendLabels] = patworks.plot.internal.drawPoints(ax, data.Reference, ...
        data.Predicted, spec, data.SampleID, XLabel="Reference", YLabel="Predicted");
    xlim(ax, limits); ylim(ax, limits);
    daspect(ax, [1 1 1]);

    card = strings(height(metrics), 1);
    for k = 1:height(metrics)
        rmse = patworks.plot.internal.formatValue(metrics.RMSE(k));
        if strlength(units) > 0
            rmse = rmse + " " + units;
        end
        card(k) = sprintf("%s %s  ·  R² %s  ·  Bias %s", metrics.Metric(k), rmse, ...
            patworks.plot.internal.formatValue(metrics.R2(k)), ...
            patworks.plot.internal.formatValue(metrics.Bias(k)));
    end
    graphics.Metrics = patworks.plotting.internal.metricsBox(ax, card, Location="southeast");
    graphics.Legend = [];
    if numel(legendLabels) > 1
        graphics.Legend = patworks.plotting.internal.enableInteractiveLegend(ax, ...
            graphics.Points, cellstr(legendLabels), 'Location', 'northwest');
    end
    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        subtitleText = patworks.plot.internal.describeModel(model);
        if strlength(first.Name) > 0
            subtitleText = subtitleText + "  ·  " + first.Name;
        end
    end
    patworks.plot.internal.finish(ax, options.Title, subtitleText, ...
        "Reference " + responseText, "Predicted " + responseText);
    info = struct('Metrics', metrics, 'Limits', limits, 'Response', r);
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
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
