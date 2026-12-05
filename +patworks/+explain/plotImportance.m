function [fig,ax,data]=plotImportance(result,options)
    %plotImportance - Display declared feature groups and explanation spread
    %   [FIG,AX,DATA] = plotImportance(R) displays mean predictor-permutation
    %   degradation with repeated-permutation standard deviations, or mean
    %   absolute Shapley values with between-query standard deviations.
    %
    %   plotImportance(R,SampleIndex=I) displays signed local Shapley values
    %   and permutation-path deviations for query I. These bars describe
    %   variability, not confidence intervals. DATA retains their meaning.
    %
    %   plotImportance(...,XAxis=A) uses physical coordinates only when
    %   every group is a singleton raw column. Otherwise group labels are
    %   categorical. Continuous colors use Viridis; categories use tab10.
    %   Axes can select existing axes and Visible controls new figures.
    %
    %   See also permutationImportance, permutationShapley
    arguments
        result (1,1) {mustBeA(result,'struct')}
        options.SampleIndex=[]
        options.XAxis=[]
        options.Visible {mustBeTextScalar,mustBeMember(options.Visible,["on","off"])}="on"
        options.Axes=[]
        options.Title {mustBeTextScalar}=""
    end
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
    if ~isempty(options.XAxis)
        rawAxis=options.XAxis;
        if ~isnumeric(rawAxis) || ~isreal(rawAxis) || ~isvector(rawAxis) || any(~isfinite(rawAxis)) || ...
                any(cellfun(@numel,result.Groups)~=1) || numel(rawAxis)<max([result.Groups{:}])
            error('patworks:explain:PlotAxis','Physical XAxis requires one coordinate per original column and singleton groups.');
        end
        axisValues=reshape(rawAxis([result.Groups{:}]),[],1);
    end
    S=patworks.plotting.Style;
    continuous=patworks.plotting.internal.colorMap('viridis');
    palette=patworks.plotting.internal.colorMap('tab10');
    if isempty(options.Axes)
        [fig,ax]=patworks.plotting.setupFigure( ...
            FigSize=S.DefaultFigSize,Visible=options.Visible);
    elseif ~isscalar(options.Axes) || ~isgraphics(options.Axes,'axes')
        error('patworks:explain:PlotAxes','Axes must identify existing MATLAB axes.');
    else
        ax=options.Axes; fig=ancestor(ax,'figure');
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
        'Mode',mode,'XAxis',axisValues,'Groups',{result.Groups}, ...
        'Labels',result.GroupNames,'Provenance',result.Provenance);
end
