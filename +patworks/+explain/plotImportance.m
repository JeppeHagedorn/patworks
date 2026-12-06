function [fig,ax,data]=plotImportance(result,options)
    %plotImportance - Bar or line plot of permutation importance or Shapley values
    %   [FIG, AX, DATA] = patworks.explain.plotImportance(R) plots the result
    %   of permutationImportance (mean score change per group, with the SD over
    %   repeats) or of permutationShapley (mean |Shapley value| per group, with
    %   the SD over query rows). Use it to see which regions matter at a
    %   glance; DATA holds the plotted numbers.
    %
    %   Inputs:
    %       R - result of permutationImportance or permutationShapley
    %
    %   Options:
    %       SampleIndex - Shapley only: plot the signed values of query row I,
    %                     with the SD over permutation orders ([] = all rows)
    %       Axis        - one coordinate per original column (e.g. d.Axis);
    %                     used only when every group is a single column, which
    %                     then gives a line over the spectrum ([] = bars)
    %       Title       - axes title ("" = describes the plotted quantity)
    %       Parent      - existing axes to draw into ([] = new figure)
    %       Visible     - "on" (default) or "off" for a new figure
    %
    %   DATA (struct): Values, Variability, VariabilityKind, Mode ("global"
    %   or "local"), Axis (also as XAxis), Groups, Labels, Provenance.
    %
    %   Notes:
    %       Error bars show spread, not confidence intervals.
    %       Axes= is a deprecated alias of Parent= (warns once per session).
    %       XAxis= is a deprecated alias of Axis= (warns once per session).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       test = d.role("test");
    %       model = fit(patworks.regression.PLS(NumComponents=4), d.role("calibration"));
    %       edges = round(linspace(1, d.NumVariables + 1, 7));
    %       bands = arrayfun(@(k) edges(k):edges(k+1)-1, 1:6, UniformOutput=false);
    %       R = patworks.explain.permutationImportance(model, test.X, test.Y, VariableGroups=bands, NumRepeats=5);
    %       [fig, ax, data] = patworks.explain.plotImportance(R, Title="Beer: permutation importance", Visible="off");
    %       disp(data.Values.'), close(fig);
    %
    %   See also patworks.explain.permutationImportance,
    %   patworks.explain.permutationShapley, patworks.plot.importance
    arguments
        result (1,1) {mustBeA(result,'struct')}
        options.SampleIndex=[]
        options.Axis=[]
        options.XAxis   % deprecated alias of Axis
        options.Visible {patworks.internal.mustBeOnOff} = "on"
        options.Parent = []
        options.Axes   % deprecated alias of Parent
        options.Title {mustBeTextScalar}=""
    end
    options = patworks.internal.deprecatedOption(options, "Axes", "Parent", "patworks.explain.plotImportance", []);
    options = patworks.internal.deprecatedOption(options, "XAxis", "Axis", "patworks.explain.plotImportance", []);
    options.Visible = patworks.internal.onOff(options.Visible);
    if ~isfield(result,'Groups') || ~isfield(result,'Provenance')
        error('patworks:explain:PlotResult','Supply a native permutation or Shapley explanation.');
    end
    if isfield(result,'Importance')
        if ~isempty(options.SampleIndex), error('patworks:explain:PlotSample','Permutation importance is a global evaluation statistic.'); end
        values=result.MeanImportance; spread=result.StandardDeviation;
        kind="repeat-standard-deviation"; mode="global"; label="Permutation score degradation";
    elseif isfield(result,'Values')
        if isempty(options.SampleIndex)
            values=mean(abs(result.Values),1).'; spread=std(abs(result.Values),0,1).';
            kind="between-query-standard-deviation"; mode="global"; label="Mean absolute group Shapley value";
        else
            row=options.SampleIndex;
            if ~isnumeric(row) || ~isreal(row) || ~isscalar(row) || ~isfinite(row) || ...
                    row<1 || row>size(result.Values,1) || fix(row)~=row
                error('patworks:explain:PlotSample','SampleIndex must identify one explained query row.');
            end
            values=result.Values(row,:).'; spread=result.StandardDeviation(row,:).';
            kind="permutation-path-standard-deviation"; mode="local"; label="Signed group Shapley value";
        end
    else
        error('patworks:explain:PlotResult','Supply a native permutation or Shapley explanation.');
    end
    axisValues=[];
    if ~isempty(options.Axis)
        rawAxis=options.Axis;
        if ~isnumeric(rawAxis) || ~isreal(rawAxis) || ~isvector(rawAxis) || any(~isfinite(rawAxis)) || ...
                any(cellfun(@numel,result.Groups)~=1) || numel(rawAxis)<max([result.Groups{:}])
            error('patworks:explain:PlotAxis','Physical Axis requires one coordinate per original column and singleton groups.');
        end
        axisValues=reshape(rawAxis([result.Groups{:}]),[],1);
    end
    S=patworks.plotting.Style;
    continuous=patworks.plotting.internal.colorMap('viridis');
    palette=patworks.plotting.internal.colorMap('tab10');
    if isempty(options.Parent)
        [fig,ax]=patworks.plotting.setupFigure( ...
            FigSize=S.DefaultFigSize,Visible=options.Visible);
    elseif ~isscalar(options.Parent) || ~isgraphics(options.Parent,'axes')
        error('patworks:explain:PlotAxes','Axes must identify existing MATLAB axes.');
    else
        ax=options.Parent; fig=ancestor(ax,'figure');
        patworks.plotting.internal.styleAxes(ax);
    end
    colormap(ax,continuous); colororder(ax,palette);
    hold(ax,'on');
    if isempty(axisValues)
        patworks.plotting.internal.styleAxes(ax,Mode="bar");
        locations=(1:numel(values)).';
        barColors=repmat(palette(1,:),numel(values),1);
        barColors(values<0,:)=repmat(palette(2,:),nnz(values<0),1);
        hBar=bar(ax,locations,values,0.68,'FaceColor','flat','CData',barColors, ...
            'FaceAlpha',0.82,'EdgeColor',[0.18 0.22 0.28],'LineWidth',0.55);
        patworks.plotting.internal.attachDataTips(hBar, ...
            {'Group',result.GroupNames(:);'Spread (±SD)',spread(:)}, ...
            XLabel='Group index',YLabel=label);
        if any(values<0)
            yline(ax,0,'-','Color',patworks.plotting.internal.colorRgb(S.ZeroLineColor), ...
                'LineWidth',1.0,'HandleVisibility','off');
        end
        errorbar(ax,locations,values,spread,'k.','LineWidth',1.1,'CapSize',4,'HandleVisibility','off');
        xticks(ax,locations); xticklabels(ax,result.GroupNames);
        ax.TickLabelInterpreter='none';
        xlabel(ax,'Declared raw feature group','FontName',S.FontName);
    else
        patworks.plotting.internal.styleAxes(ax,Mode="spectral");
        [sortedAxis,order]=sort(axisValues(:).');
        vSorted=values(order).'; sSorted=spread(order).';
        if numel(sortedAxis)>20
            bandPatch=patch(ax,[sortedAxis fliplr(sortedAxis)], ...
                [vSorted-sSorted fliplr(vSorted+sSorted)],palette(1,:), ...
                'FaceAlpha',0.18,'EdgeColor','none','DisplayName','±1 SD');
            bandPatch.HitTest='off'; bandPatch.PickableParts='none';
            hLine=plot(ax,sortedAxis,vSorted,'-','Color',palette(1,:), ...
                'LineWidth',S.LineWidth,'DisplayName','Importance');
            patworks.plotting.internal.attachDataTips(hLine, ...
                {'Spread (±SD)',sSorted(:)},XLabel='Feature coordinate',YLabel=label);
        else
            hErr=errorbar(ax,axisValues,values,spread,'o-','Color',palette(1,:), ...
                'MarkerFaceColor',palette(1,:),'MarkerSize',5,'LineWidth',1.4);
            patworks.plotting.internal.attachDataTips(hErr, ...
                {'Spread (±SD)',spread(:)},XLabel='Feature coordinate',YLabel=label);
        end
        if any(values<0)
            yline(ax,0,':','Color',patworks.plotting.internal.colorRgb(S.ZeroLineColor),'HandleVisibility','off');
        end
        xlabel(ax,'Raw feature coordinate','FontName',S.FontName);
    end
    ylabel(ax,label,'FontName',S.FontName);
    titleText=string(options.Title);
    if strlength(titleText)==0, titleText=mode+" explanation ("+replace(kind,"-"," ")+")"; end
    title(ax,titleText,'FontName',S.FontName,'FontWeight','bold','Interpreter','none');
    data=struct('Values',values,'Variability',spread,'VariabilityKind',kind, ...
        'Mode',mode,'Axis',axisValues,'XAxis',axisValues,'Groups',{result.Groups}, ...
        'Labels',result.GroupNames,'Provenance',result.Provenance);
end
