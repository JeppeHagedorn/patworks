function [fig,view] = plotRegressionResiduals(stats,options)
    %plotRegressionResiduals - Plot prediction errors against the reference, per cohort
    %   Lower-level drawing function used by the inspectors; for a standard
    %   figure use patworks.plot.residuals. [FIG, VIEW] = patworks.plotting.
    %   plotRegressionResiduals(STATS) draws prediction error against the
    %   reference value from a patworks.metrics.regressionStatistics result,
    %   one panel per cohort, with the same batch colors in every panel.
    %
    %   Options:
    %       Response - response index or name (default 1)
    %       Cohorts  - cohorts to draw (default all)
    %       Unit     - "scan" (default) or "specimen" (equally weighted
    %                  specimen means)
    %       Visible  - "on" (default) or "off"
    %
    %   Result:
    %       VIEW - Axes, Points, OriginalRows (input rows of the points, or
    %              rows of the SpecimenMeans table with Unit="specimen")
    %
    %   Example:
    %       d = patworks.datasets.load("tablets");
    %       model = fit(patworks.regression.PLS(NumComponents=5), d.role("calibration"));
    %       test = d.role("test");
    %       stats = patworks.metrics.regressionStatistics(test.Y, predict(model, test), Cohorts="Instrument " + test.Samples.Instrument);
    %       [fig, view] = patworks.plotting.plotRegressionResiduals(stats, Visible="off");
    %
    %   See also patworks.plot.residuals, patworks.metrics.regressionStatistics, patworks.inspector.PLSInspector
    arguments
        stats (1,1) struct
        options.Response = 1
        options.Unit (1,1) string {mustBeMember(options.Unit,["scan","specimen"])} = "scan"
        options.Cohorts string = strings(0,1)
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    required = ["Observed","Residuals","ResponseNames","Cohorts","Batches"];
    if ~all(isfield(stats,required))
        error('patworks:plotting:RegressionStatistics','Supply a result from regressionStatistics.');
    end
    [n,nResponses] = size(stats.Observed);
    if ~isnumeric(stats.Observed) || ~isreal(stats.Observed) || ~ismatrix(stats.Observed) || isempty(stats.Observed) || ...
            ~isnumeric(stats.Residuals) || ~isreal(stats.Residuals) || ~isequal(size(stats.Residuals),[n nResponses]) || ...
            ~isstring(stats.ResponseNames) || numel(stats.ResponseNames)~=nResponses || ...
            ~isstring(stats.Cohorts) || ~isequal(size(stats.Cohorts),[n 1]) || ...
            ~(isempty(stats.Batches) || (isstring(stats.Batches) && isequal(size(stats.Batches),[n 1])))
        error('patworks:plotting:RegressionStatistics','Check the response dimensions and row labels in the supplied result.');
    end
    if isnumeric(options.Response)
        validateattributes(options.Response,{'numeric'},{'scalar','integer','positive','<=',numel(stats.ResponseNames)});
        j = options.Response;
    else
        tryName = string(options.Response);
        if ~isscalar(tryName) || ~ismember(tryName,stats.ResponseNames)
            error('patworks:plotting:RegressionResponse','Response must identify one response column.');
        end
        j = find(stats.ResponseNames==tryName,1);
    end
    responseIndex = j;
    sourceRows = (1:n)';
    specimens = strings(0,1);
    if options.Unit=="specimen"
        if ~isfield(stats,'SpecimenMeans') || isempty(stats.SpecimenMeans)
            error('patworks:plotting:RegressionSpecimens','Supply statistics computed with SpecimenIDs.');
        end
        sourceRows = find(stats.SpecimenMeans.Response==stats.ResponseNames(j));
        records = stats.SpecimenMeans(sourceRows,:);
        specimens = records.SpecimenID;
        stats.Observed = records.Observed;
        stats.Residuals = records.Residual;
        stats.Cohorts = records.Cohort;
        stats.Batches = strings(0,1);
        stats.ResponseNames = stats.ResponseNames(j);
        j = 1;
    end
    available = unique(stats.Cohorts,'stable');
    cohorts = options.Cohorts(:);
    if isempty(cohorts), cohorts = available; end
    if ~all(ismember(cohorts,available)) || numel(unique(cohorts))~=numel(cohorts)
        error('patworks:plotting:RegressionCohorts','Select distinct cohorts present in the result.');
    end
    S = patworks.plotting.Style;
    baseTab10 = patworks.plotting.internal.colorMap('tab10');
    palette = baseTab10;
    hasBatches = ~isempty(stats.Batches);
    names = strings(0,1);
    if hasBatches
        included = ismember(stats.Cohorts,cohorts);
        names = unique(stats.Batches(included),'stable');
        [~,codes] = ismember(stats.Batches,names);
        palette = baseTab10(mod((1:numel(names))-1,size(baseTab10,1))+1,:);
    end
    fig = figure('Visible',options.Visible,'Name','Regression residuals', ...
        'NumberTitle','off','Color','white','DefaultAxesColorOrder',baseTab10, ...
        'Colormap',patworks.plotting.internal.colorMap('viridis'));
    patworks.plotting.internal.lightFigure(fig);
    width = min(3,numel(cohorts));
    height = ceil(numel(cohorts)/width);
    fig.Position(3:4) = [min(1480,450*width+100),min(930,320*height+110)];
    layout = tiledlayout(fig,height,width,'TileSpacing','compact','Padding','compact');
    heading = "Prediction residuals for ";
    if options.Unit=="specimen", heading = "Specimen-mean residuals for "; end
    title(layout,heading+stats.ResponseNames(j), ...
        'FontName',S.FontName,'FontSize',S.TitleFontSize,'FontWeight','bold','Interpreter','none');
    panels = gobjects(numel(cohorts),1);
    points = gobjects(size(panels));
    originalRows = cell(numel(cohorts),1);
    for k = 1:numel(cohorts)
        ax = nexttile(layout);
        patworks.plotting.internal.styleAxes(ax,Mode="scatter",Compact=numel(cohorts)>=2);
        hold(ax,'on');
        panels(k) = ax;
        y = stats.Observed(:,j);
        e = stats.Residuals(:,j);
        rows = find(stats.Cohorts==cohorts(k) & isfinite(y) & isfinite(e));
        originalRows{k} = sourceRows(rows);
        yline(ax,0,'-','Color',patworks.plotting.internal.colorRgb(S.ZeroLineColor),'LineWidth',1.1);
        if hasBatches
            points(k) = scatter(ax,y(rows),e(rows),36,codes(rows),'filled', ...
                'MarkerFaceAlpha',0.80,'MarkerEdgeColor','white','LineWidth',0.5);
            colormap(ax,palette);
            clim(ax,[0.5 numel(names)+0.5]);
        else
            points(k) = scatter(ax,y(rows),e(rows),36,baseTab10(1,:),'filled', ...
                'MarkerFaceAlpha',0.80,'MarkerEdgeColor','white','LineWidth',0.5);
        end
        if isempty(rows)
            text(ax,.5,.75,'No paired observations','Units','normalized', ...
                'FontName',S.FontName,'HorizontalAlignment','center');
        else
            if options.Unit=="specimen"
                points(k).DataTipTemplate.DataTipRows(end+1) = dataTipTextRow('Specimen',specimens(rows));
            else
                points(k).DataTipTemplate.DataTipRows(end+1) = dataTipTextRow('Input row',sourceRows(rows));
            end
            if hasBatches
                points(k).DataTipTemplate.DataTipRows(end+1) = dataTipTextRow('Batch',stats.Batches(rows));
            end
            points(k).DataTipTemplate.Interpreter = 'none';
            % Scale-stable, as the RMSE and bias of regressionStatistics.
            moments = patworks.metrics.internal.agreementMoments(zeros(numel(rows),1),e(rows),[]);
            rmseCohort = moments.RMS;
            biasCohort = moments.Bias;
            patworks.plotting.internal.metricsBox(ax, ...
                sprintf('n = %d | RMSE = %.3g | Bias = %+.2g', ...
                numel(rows),rmseCohort,biasCohort),Location="southeast");
        end
        xlabel(ax,'Observed response','FontName',S.FontName);
        ylabel(ax,'Predicted minus observed','FontName',S.FontName);
        title(ax,cohorts(k),'FontName',S.FontName,'FontWeight','bold','Interpreter','none');
    end
    if numel(panels)>1, linkaxes(panels,'xy'); end
    key = gobjects(0);
    if hasBatches
        key = colorbar(panels(end));
        key.Layout.Tile = 'east';
        ticks = unique(round(linspace(1,numel(names),min(numel(names),12))));
        key.Ticks = ticks;
        key.TickLabels = names(ticks);
        key.TickLabelInterpreter = 'none';
        key.Label.String = 'Batch';
    end
    view = struct('Axes',panels,'Points',points,'OriginalRows',{originalRows}, ...
        'Cohorts',cohorts,'BatchNames',names,'Colorbar',key,'ResponseIndex',responseIndex,'Unit',options.Unit);
end
