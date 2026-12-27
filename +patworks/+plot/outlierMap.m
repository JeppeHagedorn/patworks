function h = outlierMap(model, data, options)
    %outlierMap - Plot score distance (Hotelling T²) against orthogonal distance (Q)
    %   H = patworks.plot.outlierMap(MODEL,D) projects the SpectralData D
    %   through MODEL (a fitted PCA, PLS or pipeline ending in one) and
    %   plots each sample's Hotelling T² (distance within the model plane)
    %   against its Q residual (squared distance to the model plane), with
    %   both 95 % limits as coral dashed lines. It answers: which samples
    %   are unusual, and how?
    %
    %   The limits split the map into four quadrants (H.Info.Quadrants):
    %       regular             - T² and Q below their limits
    %       good leverage       - T² above, Q below: extreme but well modelled
    %       orthogonal outlier  - Q above, T² below: structure the model lacks
    %       bad leverage        - both above: extreme and badly modelled
    %
    %   Both statistics are plotted on their own (squared) scale. T² uses
    %   patworks.outliers.HotellingT2 (N-1 score variances) and ONE limit
    %   for every plotted row, the limit for new samples
    %   A(n²-1)/(n(n-A))·F^-1(Confidence; A, n-A) (PredictionLimit),
    %   calibration rows included. The limit of a calibration row is lower
    %   (H.Info.T2CalibrationLimit), so a calibration sample between the
    %   two limits is "regular" here but flagged by sampleDiagnostics,
    %   OutlierTriagePlot, the Diagnostics window, the inspectors and
    %   predict(HotellingT2, X, Cohort="calibration"), which compare each
    %   cohort with its own limit (docs/DIAGNOSTICS.md). Q uses
    %   patworks.outliers.QResiduals (Jackson-Mudholkar limit by default),
    %   in the units of the model input (after preprocessing). The limits
    %   are set on the Calibration data; by default the rows of D with
    %   Role "calibration", or all of D when it has none.
    %
    %   Options:
    %       Calibration - SpectralData or matrix that sets the limits
    %       Confidence  - limit level (default 0.95)
    %       QLimitMethod - "jackson-mudholkar" (default), "chi-square" or
    %                     "percentile"
    %       ColorBy     - response name, Samples column, "role" or vector
    %       NumLabels   - label this many samples beyond a limit (default 5)
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per sample (SampleID, T2, Q, Quadrant, and
    %   Color, ColorMissing with ColorBy; samples without a ColorBy value
    %   are drawn in grey). H.Info holds T2Limit, T2CalibrationLimit,
    %   QLimit, Confidence, NumComponents, LimitReference and Quadrants
    %   (count per quadrant).
    %
    %   To explore instead (step through components, click a sample to mark
    %   it in every view, plot any two diagnostics), use
    %   patworks.inspect(MODEL,D).
    %
    %   Example:
    %       d = patworks.datasets.load("tablets");
    %       model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
    %           patworks.regression.PLS(NumComponents=5)}), d.role("calibration"));
    %       patworks.plot.outlierMap(model, d.role(["calibration","test"]), ColorBy="role");
    %
    %   See also patworks.plot.distances, patworks.plot.contributions,
    %       patworks.outliers.HotellingT2, patworks.outliers.QResiduals,
    %       patworks.inspect
    arguments
        model
        data
        options.Calibration = []
        options.Confidence (1,1) double {mustBeGreaterThan(options.Confidence, 0), ...
            mustBeLessThan(options.Confidence, 1)} = 0.95
        options.QLimitMethod (1,1) string {mustBeMember(options.QLimitMethod, ...
            ["jackson-mudholkar","chi-square","percentile"])} = "jackson-mudholkar"
        options.ColorBy = []
        options.NumLabels (1,1) double {mustBeInteger, mustBeNonnegative} = 5
        options.Title (1,1) string = "Outlier map"
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    d = patworks.plot.internal.asData(data);
    [reference, referenceText] = patworks.plot.internal.bReference(d, options.Calibration);
    stats = patworks.plot.internal.bOutlierStats(model, d, reference, ...
        options.Confidence, options.QLimitMethod);
    t2 = stats.T2; q = stats.Q;
    highT2 = t2 > stats.T2Limit;
    highQ = q > stats.QLimit;
    names = ["regular"; "good leverage"; "orthogonal outlier"; "bad leverage"];
    quadrant = repmat(names(1), d.NumSamples, 1);
    quadrant(highT2 & ~highQ) = names(2);
    quadrant(~highT2 & highQ) = names(3);
    quadrant(highT2 & highQ) = names(4);
    counts = zeros(4, 1);
    for k = 1:4
        counts(k) = nnz(quadrant == names(k));
    end

    spec = patworks.plot.internal.colorSpec(d, options.ColorBy);
    k = stats.NumComponents;
    xText = sprintf("Hotelling T² (%d %s, dimensionless)", k, stats.ComponentWord);
    yText = "Q residual (sum of squares, model-input units²)";
    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "square", options.Visible);
    S = patworks.plotting.Style;
    coral = patworks.plotting.internal.colorRgb(S.ThresholdColor);
    level = patworks.plot.internal.formatValue(100 * options.Confidence) + " %";
    graphics = struct();
    graphics.Limits = [ ...
        xline(ax, stats.T2Limit, '--', "T² " + level, 'Color', coral, 'LineWidth', 1.2, ...
            'LabelVerticalAlignment', 'top', 'HandleVisibility', 'off'); ...
        yline(ax, stats.QLimit, '--', "Q " + level, 'Color', coral, 'LineWidth', 1.2, ...
            'LabelHorizontalAlignment', 'right', 'HandleVisibility', 'off')];
    [graphics.Points, legendLabels, graphics.Colorbar] = patworks.plot.internal.drawPoints( ...
        ax, t2, q, spec, d.SampleID, XLabel="T²", YLabel="Q");
    severity = max(t2 / stats.T2Limit, q / stats.QLimit) - 1;
    graphics.Labels = patworks.plot.internal.bLabelTop(ax, t2, q, d.SampleID, severity, ...
        options.NumLabels);
    xlim(ax, [0, 1.08 * max([t2; stats.T2Limit])]);
    % A free strip at the top for the card and the name of the T² limit.
    ylim(ax, [0, 1.25 * max([q; stats.QLimit])]);

    % Short lines: they stay clear of the name of the T² limit.
    graphics.Metrics = patworks.plot.internal.card(ax, ...
        ["Orthogonal outliers "; "Bad leverage "; "Good leverage "; "Regular "] + counts([3 4 2 1]));
    graphics.Legend = [];
    if numel(legendLabels) > 1
        % Outside: the card has the free corner, samples fill the others.
        graphics.Legend = patworks.plotting.internal.enableInteractiveLegend(ax, ...
            graphics.Points, cellstr(legendLabels), 'Location', 'northeastoutside');
    end
    subtitleText = patworks.plot.internal.bSubtitle(options.Subtitle, model, d);
    patworks.plot.internal.finish(ax, options.Title, subtitleText, xText, yText);

    data = table(string(d.SampleID), t2, q, quadrant, ...
        'VariableNames', {'SampleID', 'T2', 'Q', 'Quadrant'});
    data = patworks.plot.internal.addColorColumns(data, spec);
    info = struct('T2Limit', stats.T2Limit, 'T2CalibrationLimit', stats.T2CalibrationLimit, ...
        'QLimit', stats.QLimit, ...
        'Confidence', options.Confidence, 'T2Method', stats.T2Method, 'QLimitMethod', options.QLimitMethod, ...
        'NumComponents', k, 'LimitReference', referenceText, ...
        'Quadrants', table(names, counts, 'VariableNames', {'Quadrant', 'N'}));
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end
