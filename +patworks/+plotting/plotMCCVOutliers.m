function [fig, ax, handles] = plotMCCVOutliers(mccv, options)
    %plotMCCVOutliers - Plot each sample's Monte Carlo CV error mean against its spread
    %   Lower-level drawing function; patworks.plot has no Monte Carlo CV
    %   view (patworks.plot.outlierMap is the standard T²/Q outlier view).
    %   [FIG, AX, H] = patworks.plotting.plotMCCVOutliers(MCCV) draws, for a
    %   patworks.outliers.mccvOutlierMap result, the SD of each sample's
    %   out-of-sample error against its mean absolute error, colored by
    %   class (inlier, y-error suspect, leverage-sensitive, joint outlier),
    %   with the robust cutoffs and labels on flagged samples.
    %
    %   Options:
    %       Parent          - axes to draw into (default a new figure)
    %       AnnotateFlagged - label flagged samples (default true)
    %       ShowMetrics     - draw the summary box (default true)
    %       Title           - axes title (default automatic)
    %       Visible         - "on" (default) or "off"
    %
    %   Result:
    %       H - struct of graphics handles
    %
    %   Notes:
    %       Axes= is a deprecated alias of Parent= (warns once per session).
    %       ShowMetricsBox= is a deprecated alias of ShowMetrics= (warns once per session).
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       mccv = patworks.outliers.mccvOutlierMap(4, cal.X, cal.Y, NumResamples=50, NJobs=1);
    %       [fig, ax] = patworks.plotting.plotMCCVOutliers(mccv, Visible="off");
    %
    %   See also patworks.outliers.mccvOutlierMap, patworks.plot.outlierMap

    arguments
        mccv (1,1) struct
        options.Parent = []
        options.Axes   % deprecated alias of Parent
        options.AnnotateFlagged (1,1) logical = true
        options.ShowMetrics (1,1) logical = true
        options.ShowMetricsBox (1,1) logical   % deprecated alias of ShowMetrics
        options.Title string = ""
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options = patworks.internal.deprecatedOption(options, "Axes", "Parent", "patworks.plotting.plotMCCVOutliers", []);
    options = patworks.internal.deprecatedOption(options, "ShowMetricsBox", "ShowMetrics", "patworks.plotting.plotMCCVOutliers", true);
    options.Visible = patworks.internal.onOff(options.Visible);

    if ~all(isfield(mccv, {'SampleTable','MeanCutoff','SDCutoff','Category'}))
        error('patworks:plotting:InvalidMCCVResult', ...
            'Supply a struct returned by patworks.outliers.mccvOutlierMap.');
    end

    S = patworks.plotting.Style;
    tab10 = patworks.plotting.internal.colorMap('tab10');
    redColor = patworks.plotting.internal.colorRgb(S.ThresholdColor);

    if isempty(options.Parent)
        [fig, ax] = patworks.plotting.setupFigure(FigSize=[8.6 6.0], Visible=options.Visible);
    else
        ax = options.Parent;
        fig = ancestor(ax, 'figure');
    end

    patworks.plotting.internal.styleAxes(ax, Mode="scatter");
    hold(ax, 'on');

    tbl = mccv.SampleTable;
    cats = ["inlier", "leverage-sensitive", "y-error-suspect", "joint-outlier"];
    labels = ["Inlier", "Leverage-Sensitive (X)", "Y-Assay Suspect", "Joint X+Y Anomaly"];
    colors = [tab10(1,:); tab10(3,:); tab10(2,:); redColor];
    markers = {'o', '^', 's', 'd'};

    scatters = gobjects(0);
    for c = 1:numel(cats)
        mask = mccv.Category == cats(c) & isfinite(mccv.MeanAbsError) & isfinite(mccv.ErrorSD);
        if ~any(mask), continue; end
        sc = scatter(ax, mccv.MeanAbsError(mask), mccv.ErrorSD(mask), 58, ...
            markers{c}, 'MarkerFaceColor', colors(c,:), 'MarkerEdgeColor', colors(c,:)*0.75, ...
            'MarkerFaceAlpha', 0.82, 'LineWidth', 1.0, 'DisplayName', labels(c));
        patworks.plotting.internal.attachDataTips(sc, ...
            {'Sample', tbl.SampleID(mask); ...
             'Index', tbl.SampleIndex(mask); ...
             'Signed Bias', tbl.MeanSignedError(mask); ...
             'Test Splits', tbl.TestCount(mask)}, ...
            XLabel="Mean |Error|", YLabel="Error SD");
        scatters(end+1) = sc; %#ok<AGROW>
    end

    hCutX = xline(ax, mccv.MeanCutoff, '--', 'Color', redColor, 'LineWidth', 1.5, ...
        'DisplayName', sprintf('Mean Cutoff (%.3g)', mccv.MeanCutoff));
    hCutY = yline(ax, mccv.SDCutoff, '-.', 'Color', redColor, 'LineWidth', 1.5, ...
        'DisplayName', sprintf('SD Cutoff (%.3g)', mccv.SDCutoff));

    annHandles = gobjects(0);
    if options.AnnotateFlagged && ~isempty(mccv.FlaggedIndices)
        idx = mccv.FlaggedIndices;
        annHandles = patworks.plotting.annotatePoints( ...
            ax, mccv.MeanAbsError(idx), mccv.ErrorSD(idx), tbl.SampleID(idx));
    end

    xlabel(ax, 'Out-of-Sample Mean Absolute Error', 'FontName', S.FontName);
    ylabel(ax, 'Out-of-Sample Prediction SD', 'FontName', S.FontName);
    if strlength(options.Title) > 0
        ttl = options.Title;
    else
        ttl = sprintf('MCCV Outlier Triage Map (%d Splits, %.0f%% Train)', ...
            mccv.NumIterations, 100*mccv.TrainFraction);   % fields of every release
    end
    title(ax, ttl, 'FontName', S.FontName, 'FontSize', S.TitleFontSize, ...
        'FontWeight', 'bold', 'Interpreter', 'none');

    lgd = legend(ax, 'Location', 'best');
    patworks.plotting.internal.enableInteractiveLegend(lgd);

    hBox = gobjects(0);
    if options.ShowMetrics
        nY = nnz(mccv.Category == "y-error-suspect");
        nLev = nnz(mccv.Category == "leverage-sensitive");
        nJoint = nnz(mccv.Category == "joint-outlier");
        boxLines = [ ...
            sprintf('MCCV RMSE: %.4g', mccv.PooledRMSE), ...
            sprintf('Flagged: %d / %d (Y:%d, Lev:%d, Both:%d)', ...
                numel(mccv.FlaggedIndices), height(tbl), nY, nLev, nJoint)];
        hBox = patworks.plotting.internal.metricsBox(ax, boxLines, Location="northwest");
    end

    handles = struct('Scatters', scatters, 'MeanCutoffLine', hCutX, ...
        'SDCutoffLine', hCutY, 'Annotations', annHandles, 'MetricsBox', hBox);
end
