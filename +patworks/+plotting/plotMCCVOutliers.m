function [fig, ax, handles] = plotMCCVOutliers(mccv, options)
    %plotMCCVOutliers - Render an interactive R2026b MCCV Mean-SD outlier map
    %   [FIG, AX, H] = patworks.plotting.plotMCCVOutliers(MCCV) plots
    %   out-of-sample ErrorSD versus MeanAbsError (or |MeanSignedError|)
    %   with Tableau 10 categorical outlier archetypes, coral red (#E15759)
    %   robust cutoffs, zoom-tracking sample annotations, and hover DataTips.
    %
    %   See also patworks.outliers.mccvOutlierMap

    arguments
        mccv (1,1) struct
        options.Axes = []
        options.AnnotateFlagged (1,1) logical = true
        options.ShowMetricsBox (1,1) logical = true
        options.Title string = ""
        options.Visible (1,1) string {mustBeMember(options.Visible,["on","off"])} = "on"
    end

    if ~all(isfield(mccv, {'SampleTable','MeanCutoff','SDCutoff','Category'}))
        error('patworks:plotting:InvalidMCCVResult', ...
            'Supply a struct returned by patworks.outliers.mccvOutlierMap.');
    end

    S = patworks.plotting.Style;
    tab10 = patworks.plotting.internal.colorMap('tab10');
    redColor = patworks.plotting.internal.colorRgb(S.ThresholdColor);

    if isempty(options.Axes)
        [fig, ax] = patworks.plotting.setupFigure(FigSize=[8.6 6.0], Visible=options.Visible);
    else
        ax = options.Axes;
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
            mccv.NumIterations, 100*mccv.TrainFraction);
    end
    title(ax, ttl, 'FontName', S.FontName, 'FontSize', S.TitleFontSize, ...
        'FontWeight', 'bold', 'Interpreter', 'none');

    lgd = legend(ax, 'Location', 'best');
    patworks.plotting.internal.enableInteractiveLegend(lgd);

    hBox = gobjects(0);
    if options.ShowMetricsBox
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
