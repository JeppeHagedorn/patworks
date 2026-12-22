function [statistics,fig] = calibrationPerformance(yCal,fitCal,cvCal,yTest,fitTest,options)
    %calibrationPerformance - Compare fitted, cross-validated and test responses
    %   [STATS,FIG] = calibrationPerformance(Y,FIT,CV,YTEST,TEST) reports
    %   one response per row. CV contains one held-out prediction per
    %   calibration row, in the same order as Y. FIT and TEST come from
    %   the model refitted on all calibration rows.
    %
    %   CreateFigure=false returns the statistics without a figure.
    %   See also patworks.metrics.regressionStatistics, demoPipelineTuning
    arguments
        yCal (:,1) double {mustBeFinite,mustBeNonempty}
        fitCal (:,1) double {mustBeFinite,mustBeNonempty}
        cvCal (:,1) double {mustBeFinite,mustBeNonempty}
        yTest (:,1) double {mustBeFinite,mustBeNonempty}
        fitTest (:,1) double {mustBeFinite,mustBeNonempty}
        options.Units (1,1) string = "simulated units"
        options.SpecimenCounts (1,3) double = [NaN NaN NaN]
        options.Visible = demoSupport.defaultVisibility()
        options.CreateFigure (1,1) logical = true
    end
    labels = ["Calibration fit"; "Cross-validation (tuning)"; "Held-out test"];
    if all(isfinite(options.SpecimenCounts))
        labels(2) = "Grouped CV (tuning)";
    end
    observed = [yCal; yCal; yTest];
    predicted = [fitCal; cvCal; fitTest];
    cohorts = repelem(labels,[numel(yCal); numel(yCal); numel(yTest)]);
    statistics = patworks.metrics.regressionStatistics(observed,predicted,Cohorts=cohorts);
    statistics.Summary.RMSELabel = ["RMSEC"; "RMSECV"; "RMSEP"];
    statistics.Summary.RPDLabel = ["RPDC"; "RPDCV"; "RPDP"];
    fig = gobjects(0);
    if ~options.CreateFigure
        return
    end

    fig = demoSupport.newFigure('Calibration and validation performance',Visible=options.Visible);
    fig.Position(3:4) = [14 7.3];
    layout = tiledlayout(fig,2,3,'TileSpacing','compact','Padding','compact');
    title(layout,'Calibration and validation performance');
    subtitle(layout,"Errors in "+options.Units+"  |  Bias and residual = prediction minus reference", ...
        'Interpreter','none');
    colors = patworks.plotting.internal.colorMap('tab10');
    limits = [min([observed;predicted]) max([observed;predicted])];
    limits = limits + .05*max(diff(limits),1e-12)*[-1 1];
    residualLimit = 1.08*max(max(abs(statistics.Residuals)),1e-12);

    for k = 1:numel(labels)
        selected = cohorts==labels(k);
        row = statistics.Summary(k,:);
        sampleCount = sprintf('%d observations',row.N);
        if isfinite(options.SpecimenCounts(k))
            sampleCount = sprintf('%d scans from %d specimens',row.N,options.SpecimenCounts(k));
        end
        ax = nexttile(layout,k);
        comparison = patworks.plotting.PredictedVsActualPlot( ...
            observed(selected),predicted(selected),Color=colors(k,:));
        comparison.render(ax,Title=labels(k),XLabel='Reference',YLabel='Prediction');
        xlim(ax,limits); ylim(ax,limits); axis(ax,'square'); grid(ax,'on');
        biasLabel = sprintf('%+.3g',row.Bias);
        if abs(row.Bias) <= eps(max(abs(observed(selected))))
            biasLabel = '0';
        end
        subtitle(ax,{sprintf('%s %.3g   |   %s (SD/RMSE) %.3g   |   Bias %s   |   R^2 %.3f', ...
            row.RMSELabel,row.RMSE,row.RPDLabel,row.RPD,biasLabel,row.R2), ...
            sprintf('MAE %.3g   |   SEP %.3g   |   Slope %.3f',row.MAE,row.SEP,row.Slope), ...
            sampleCount});

        ax = nexttile(layout,k+numel(labels));
        scatter(ax,observed(selected),statistics.Residuals(selected),24,colors(k,:),'filled');
        yline(ax,0,'--','Color',[.35 .35 .35]);
        xlim(ax,limits); ylim(ax,[-residualLimit residualLimit]); grid(ax,'on');
        xlabel(ax,'Reference'); ylabel(ax,'Residual');
    end
end
