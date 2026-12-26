function h = blandAltman(model, data, options)
    %blandAltman - Bland-Altman plot of agreement between prediction and reference
    %   H = patworks.plot.blandAltman(MODEL,D) predicts the SpectralData D
    %   with MODEL and plots, for each sample, the difference (predicted -
    %   reference) against the mean of the two. A grey line marks the bias
    %   (mean difference) and two coral dashed lines the 95 % limits of
    %   agreement, bias ± 1.96 SD. It answers: does the NIR method agree
    %   with the reference method well enough to replace it, and does the
    %   disagreement depend on the level?
    %
    %   Rows without a reference value (NaN) are left out.
    %
    %   MODEL may also be precomputed predictions (one row per sample of
    %   D), for example out-of-fold predictions from crossValidate.
    %
    %   Options:
    %       ColorBy  - response name, Samples column, "role" or vector
    %       Response - which response, by column or name (default 1)
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per sample (SampleID, Reference, Predicted, Mean,
    %   Difference, OutsideLimit, and Color, ColorMissing with ColorBy).
    %   H.Info holds N, Bias, SD, Limits ([lower upper] limits of
    %   agreement), Multiplier (1.96) and NumOutside.
    %
    %   Notes:
    %       Like the residual limits of patworks.plot.residuals (bias ± 2
    %       SD), the limits are centred on the bias; SD is taken about it.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       model = fit(patworks.regression.PLS(NumComponents=4), d.role("calibration"));
    %       patworks.plot.blandAltman(model, d.role("test"));
    %
    %   See also patworks.plot.predicted, patworks.plot.residuals
    arguments
        model
        data
        options.ColorBy = []
        options.Response {patworks.plot.internal.mustBeResponse} = 1
        options.Title (1,1) string = "Bland-Altman agreement"
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    d = patworks.plot.internal.asData(data);
    r = patworks.plot.internal.responseIndex(options.Response, d);
    if d.NumResponses < r
        error('patworks:plot:NoReference', 'The data have no reference values for response %d.', r);
    end
    prediction = patworks.plot.internal.bPredict(model, d, r);
    reference = d.Y(:, r);
    keep = isfinite(reference) & isfinite(prediction);
    if nnz(keep) < 2
        error('patworks:plot:NoReference', ...
            'Limits of agreement need at least two samples with reference values.');
    end
    spec = patworks.plot.internal.colorSpec(d, options.ColorBy);
    spec = patworks.plot.internal.subsetSpec(spec, keep);
    reference = reference(keep);
    prediction = prediction(keep);
    ids = d.SampleID(keep);
    average = (reference + prediction) / 2;
    difference = prediction - reference;
    n = numel(difference);
    bias = mean(difference);
    sd = std(difference, 0);
    multiplier = 1.96;
    limits = bias + [-1 1] * multiplier * sd;
    outside = difference < limits(1) | difference > limits(2);

    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "square", options.Visible);
    S = patworks.plotting.Style;
    units = d.ResponseUnits(r);
    responseText = d.responseLabel(r);
    graphics = struct();
    graphics.Bias = yline(ax, bias, '-', "Bias " + withUnits(bias, units), ...
        'Color', S.ReferenceColor, 'LineWidth', 1.0, 'LabelHorizontalAlignment', 'left', ...
        'HandleVisibility', 'off');
    coral = patworks.plotting.internal.colorRgb(S.ThresholdColor);
    graphics.Limits = [ ...
        yline(ax, limits(2), '--', "+1.96 SD", 'Color', coral, 'LineWidth', 1.2, ...
            'LabelHorizontalAlignment', 'left', 'HandleVisibility', 'off'); ...
        yline(ax, limits(1), '--', char(8722) + "1.96 SD", 'Color', coral, 'LineWidth', 1.2, ...
            'LabelHorizontalAlignment', 'left', 'LabelVerticalAlignment', 'bottom', ...
            'HandleVisibility', 'off')];
    [graphics.Points, legendLabels, graphics.Colorbar] = patworks.plot.internal.drawPoints( ...
        ax, average, difference, spec, ids, XLabel="Mean", YLabel="Difference");
    patworks.plotting.internal.includeInLimits(ax, [graphics.Bias; graphics.Limits]);

    card = ["Bias " + withUnits(bias, units) + "  ·  SD " + withUnits(sd, units); ...
        "95 % limits " + patworks.plot.internal.formatValue(limits(1)) + " to " + ...
        withUnits(limits(2), units) + "  ·  n = " + n];
    graphics.Metrics = patworks.plot.internal.card(ax, card);
    graphics.Legend = [];
    if numel(legendLabels) > 1
        graphics.Legend = patworks.plotting.internal.enableInteractiveLegend(ax, ...
            graphics.Points, cellstr(legendLabels), ...
            'Location', patworks.plot.internal.legendCorner(ax, graphics.Metrics));
    end
    subtitleText = patworks.plot.internal.bSubtitle(options.Subtitle, model, d, n);
    patworks.plot.internal.finish(ax, options.Title, subtitleText, ...
        "Mean of predicted and reference " + responseText, ...
        "Predicted " + char(8722) + " reference " + responseText);

    data = table(string(ids), reference, prediction, average, difference, outside, ...
        'VariableNames', {'SampleID', 'Reference', 'Predicted', 'Mean', 'Difference', 'OutsideLimit'});
    data = patworks.plot.internal.addColorColumns(data, spec);
    info = struct('Response', r, 'N', n, 'Bias', bias, 'SD', sd, 'Limits', limits, ...
        'Multiplier', multiplier, 'NumOutside', nnz(outside));
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end

function text = withUnits(value, units)
    % A value that is not defined reads "n/a" and takes no unit.
    text = patworks.plot.internal.formatValue(value);
    if isfinite(value) && strlength(units) > 0
        text = text + " " + units;
    end
end
