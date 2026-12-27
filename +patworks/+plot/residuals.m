function h = residuals(model, data, options)
    %residuals - Plot prediction residuals against prediction, reference, order or time
    %   H = patworks.plot.residuals(MODEL,D) predicts the SpectralData D with
    %   MODEL and plots each residual (predicted - reference) against the
    %   prediction, with a grey dotted zero line and a metrics card. It
    %   answers: are the errors random, or do they depend on the level
    %   (curvature, heteroscedasticity), the sample order or time (drift)?
    %
    %   Rows without a reference value (NaN) are left out.
    %
    %   MODEL may also be precomputed predictions (one row per sample of
    %   D), for example out-of-fold predictions from crossValidate.
    %
    %   Options:
    %       Versus     - "predicted" (default), "reference", "order" (row
    %                    number in D) or "time" (a Samples column)
    %       TimeColumn - Samples column for Versus="time" (default "Time");
    %                    datetime columns are shown as hours from the first
    %                    sample, durations in hours
    %       Limits     - coral dashed lines at bias ± 2 SD of the residuals
    %                    (bias = mean residual, SD about the bias), with a
    %                    grey line at the bias (default false)
    %       ColorBy    - response name, Samples column, "role" or vector
    %       Response   - which response, by column or name (default 1)
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per sample (SampleID, RowNumber, X, Reference,
    %   Predicted, Residual, OutsideLimit, and Color, ColorMissing with
    %   ColorBy). H.Info holds Versus, N, RMSE, Bias, SD, Limits
    %   ([bias - 2 SD, bias + 2 SD] or empty) and NumOutside.
    %
    %   Notes:
    %       The limits are centred on the bias, like the Bland-Altman limits
    %       of agreement (bias ± 1.96 SD), so a biased model flags samples
    %       on both sides; a grey line marks the bias.
    %       A model that predicts fewer responses than Response errors
    %       (patworks:plot:ResponseMismatch) instead of using another one.
    %
    %   Example:
    %       d = patworks.datasets.load("tablets");
    %       model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
    %           patworks.regression.PLS(NumComponents=5)}), d.role("calibration"));
    %       patworks.plot.residuals(model, d.role("test"), Versus="reference", ...
    %           ColorBy="Instrument", Limits=true);
    %
    %   See also patworks.plot.predicted, patworks.plot.blandAltman,
    %       patworks.plot.trajectory
    arguments
        model
        data
        options.Versus (1,1) string {mustBeMember(options.Versus, ...
            ["predicted","reference","order","time"])} = "predicted"
        options.TimeColumn (1,1) string = missing
        options.Limits (1,1) logical = false
        options.ColorBy = []
        options.Response {patworks.plot.internal.mustBeResponse} = 1
        options.Title (1,1) string = "Residuals"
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
    switch options.Versus
        case "time"
            [position, xText] = patworks.plot.internal.bTimeAxis(d, options.TimeColumn, true);
        otherwise
            position = (1:d.NumSamples).';
            xText = "Sample order";
    end
    spec = patworks.plot.internal.colorSpec(d, options.ColorBy);
    keep = isfinite(reference) & isfinite(prediction) & isfinite(position);
    if ~any(keep)
        error('patworks:plot:NoReference', 'No sample has both a reference value and a prediction.');
    end
    rowNumber = find(keep);
    reference = reference(keep);
    prediction = prediction(keep);
    position = position(keep);
    residual = prediction - reference;
    spec = patworks.plot.internal.subsetSpec(spec, keep);
    responseText = d.responseLabel(r);
    switch options.Versus
        case "predicted"
            x = prediction; xText = "Predicted " + responseText;
        case "reference"
            x = reference; xText = "Reference " + responseText;
        otherwise
            x = position;
    end
    yText = "Residual " + responseText;
    ids = d.SampleID(keep);

    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "wide", options.Visible);
    S = patworks.plotting.Style;
    graphics = struct();
    graphics.ZeroLine = yline(ax, 0, ':', 'Color', S.ZeroLineColor, 'LineWidth', 1.0, ...
        'HandleVisibility', 'off');
    [graphics.Points, legendLabels, graphics.Colorbar] = patworks.plot.internal.drawPoints( ...
        ax, x, residual, spec, ids, XLabel=xText, YLabel="Residual");

    n = numel(residual);
    % Scale- and offset-stable moments, as plot.predicted and the reports.
    moments = patworks.metrics.internal.agreementMoments(reference(:), prediction(:), [], "spread");
    rmse = moments.RMS;
    bias = moments.Bias;
    sd = 0;   % std of a single residual
    if n > 1
        sd = moments.ErrorSD;
    end
    limits = zeros(1, 0);
    outside = false(n, 1);
    graphics.Limits = gobjects(0, 1);
    graphics.Bias = [];
    limitLines = gobjects(0, 1);
    if options.Limits
        limits = bias + [-2 2] * sd;
        coral = patworks.plotting.internal.colorRgb(S.ThresholdColor);
        away = 'top';            % the word on the side away from the zero line
        if bias < 0
            away = 'bottom';
        end
        graphics.Bias = yline(ax, bias, '-', "Bias", 'Color', S.ReferenceColor, 'LineWidth', 1.0, ...
            'LabelHorizontalAlignment', 'right', 'LabelVerticalAlignment', away, ...
            'HandleVisibility', 'off');
        graphics.Limits = [ ...
            yline(ax, limits(2), '--', "Bias +2 SD", 'Color', coral, 'LineWidth', 1.2, ...
                'LabelHorizontalAlignment', 'left', 'HandleVisibility', 'off'); ...
            yline(ax, limits(1), '--', "Bias " + char(8722) + "2 SD", 'Color', coral, 'LineWidth', 1.2, ...
                'LabelHorizontalAlignment', 'left', 'LabelVerticalAlignment', 'bottom', ...
                'HandleVisibility', 'off')];
        limitLines = [graphics.Bias; graphics.Limits];
        outside = residual > limits(2) | residual < limits(1);
    end
    ax.XLimitMethod = 'padded';   % no marker on the frame
    ax.YLimitMethod = 'padded';
    % Also without limits: an earlier draw into these axes may have widened them.
    patworks.plotting.internal.includeInLimits(ax, limitLines);

    units = d.ResponseUnits(r);
    shownBias = bias;
    if abs(bias) < 1e-12 * max(abs(reference))
        shownBias = 0;   % zero up to rounding error: the card reads 0
    end
    card = "RMSE " + withUnits(rmse, units) + "  ·  Bias " + withUnits(shownBias, units) + ...
        "  ·  n = " + n;
    graphics.Metrics = patworks.plot.internal.card(ax, card);
    graphics.Legend = [];
    if numel(legendLabels) > 1
        graphics.Legend = patworks.plotting.internal.enableInteractiveLegend(ax, ...
            graphics.Points, cellstr(legendLabels), ...
            'Location', patworks.plot.internal.legendCorner(ax, graphics.Metrics));
    end
    subtitleText = patworks.plot.internal.bSubtitle(options.Subtitle, model, d, n);
    patworks.plot.internal.finish(ax, options.Title, subtitleText, xText, yText);

    data = table(string(ids), rowNumber, x, reference, prediction, residual, outside, ...
        'VariableNames', {'SampleID', 'RowNumber', 'X', 'Reference', 'Predicted', 'Residual', 'OutsideLimit'});
    data = patworks.plot.internal.addColorColumns(data, spec);
    info = struct('Versus', options.Versus, 'Response', r, 'N', n, 'RMSE', rmse, ...
        'Bias', bias, 'SD', sd, 'Limits', limits, 'NumOutside', nnz(outside));
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end

function text = withUnits(value, units)
    % A value that is not defined reads "n/a" and takes no unit.
    text = patworks.plot.internal.formatValue(value);
    if isfinite(value) && strlength(units) > 0
        text = text + " " + units;
    end
end
