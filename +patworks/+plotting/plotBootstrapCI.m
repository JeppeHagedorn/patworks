function h=plotBootstrapCI(results,what,components,options)
    %plotBootstrapCI - Plot bootstrap confidence bands of loadings, VIP or coefficients
    %   Lower-level drawing function used by the inspectors; for a standard
    %   figure use patworks.plot.bootstrap. H = patworks.plotting.
    %   plotBootstrapCI(R) plots the estimate and its bootstrap interval for
    %   one quantity of a bootstrapPLS or bootstrapPCA result R (by default
    %   the first present of VIP, loadings, scores, coefficients, weights),
    %   one panel per component.
    %
    %   Inputs:
    %       R    - result of patworks.modelSelection.bootstrapPLS or
    %              bootstrapPCA
    %       WHAT - "vip", "loadings", "scores", "reg" (coefficients) or
    %              "weights" (default "": the first available)
    %       C    - component (column) numbers (default up to MaxPlots)
    %
    %   Options:
    %       BandType  - "pointwise" (default) or "simultaneous" (studentised
    %                   sup-t band over all variables)
    %       Style     - "band" (default; gaps where the interval is missing)
    %                   or "errorbar"
    %       Threshold - horizontal reference (default 1 for VIP, else none);
    %                   VIP markers are filled where the lower bound is above it
    %       Highlight - mark the variables beyond the threshold or, without
    %                   one, those whose interval excludes zero (not for
    %                   scores; default true)
    %       ShowZero  - draw the zero line (default true)
    %       Axis      - axis values (default R.XAxis or 1..n)
    %       Color, LineWidth (1.5), MaxPlots (6) - appearance
    %       Visible   - "on" (default) or "off"
    %       Parent    - existing figure to draw into
    %
    %   Result:
    %       H - struct with Figure, Axes, Lines, Intervals and marker handles
    %
    %   Notes:
    %       Figure= is a deprecated alias of Parent= (warns once per session).
    %       XAxis= is a deprecated alias of Axis= (warns once per session).
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       result = patworks.modelSelection.bootstrapPLS(4, cal.X, cal.Y, NumBootstraps=100, Metadata=cal.metadata(), NJobs=1);
    %       h = patworks.plotting.plotBootstrapCI(result, Visible="off");
    %
    %   See also patworks.plot.bootstrap, patworks.modelSelection.bootstrapPLS, patworks.modelSelection.bootstrapPCA
    arguments
        results (1,1) {mustBeA(results,'struct')}
        what {mustBeTextScalar}=""
        components {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive}=[]
        options.Style {mustBeTextScalar,mustBeMember(options.Style,["band","errorbar"])}="band"
        options.BandType {mustBeTextScalar,mustBeMember(options.BandType,["pointwise","simultaneous"])}="pointwise"
        options.Visible {patworks.internal.mustBeOnOff} = "on"
        options.Parent = []
        options.Figure   % deprecated alias of Parent
        options.Axis {mustBeNumeric,mustBeReal,mustBeFinite}=[]
        options.XAxis {mustBeNumeric,mustBeReal,mustBeFinite}   % deprecated alias of Axis
        options.ShowZero (1,1) {mustBeA(options.ShowZero,'logical')}=true
        options.Threshold {mustBeNumeric,mustBeReal,mustBeFinite}=[]
        options.Highlight (1,1) {mustBeA(options.Highlight,'logical')}=true
        options.Color=[]
        options.LineWidth (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive}=1.5
        options.MaxPlots (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive}=6
    end
    options = patworks.internal.deprecatedOption(options, "Figure", "Parent", "patworks.plotting.plotBootstrapCI", []);
    options = patworks.internal.deprecatedOption(options, "XAxis", "Axis", "patworks.plotting.plotBootstrapCI", []);
    options.Visible = patworks.internal.onOff(options.Visible);
    names=["VIP","Loadings","Scores","RegressionCoefficients","Weights"];
    available=names(arrayfun(@(name)isfield(results,name),names));
    if isempty(available) || ~isfield(results,'Confidence') || ~isfield(results,'Method')
        error('patworks:plotting:PlotResult','Supply native bootstrap results with at least one quantity.');
    end
    field=string(what);
    if strlength(field)==0,field=available(1);else
        switch lower(field)
            case "vip",field="VIP";
            case "loadings",field="Loadings";
            case "scores",field="Scores";
            case {"reg","regressioncoefficients"},field="RegressionCoefficients";
            case "weights",field="Weights";
            otherwise,error('patworks:plotting:PlotQuantity','Unknown bootstrap quantity.');
        end
    end
    if ~ismember(field,available),error('patworks:plotting:PlotQuantity','The requested quantity was not bootstrapped.');end
    block=results.(field);original=block.Original;
    if options.BandType=="simultaneous"
        if ~all(isfield(block,{'SimultaneousLower','SimultaneousUpper'}))
            error('patworks:plotting:PlotResult','Simultaneous sup-t bounds are not present in this bootstrap result.');
        end
        lowerLimit=block.SimultaneousLower;upperLimit=block.SimultaneousUpper;
    else
        lowerLimit=block.Lower;upperLimit=block.Upper;
    end
    if ~isequal(size(original),size(lowerLimit),size(upperLimit))
        error('patworks:plotting:PlotResult','Estimate and CI arrays must have matching sizes.');
    end
    [n,count]=size(original);
    if isempty(components),components=1:min(count,options.MaxPlots);end
    if ~isvector(components) || any(components>count)
        error('patworks:plotting:PlotComponents','Requested components exceed the available quantity columns.');
    end
    components=reshape(components,1,[]);x=options.Axis;
    if isempty(x)
        if field=="Scores" && isfield(block,'SampleIndices'),x=block.SampleIndices;
        elseif field~="Scores" && isfield(results,'XAxis') && ~isempty(results.XAxis),x=results.XAxis;
        else,x=1:n;end
    end
    if ~isvector(x) || numel(x)~=n
        error('patworks:plotting:PlotAxis','Axis must contain one coordinate per plotted row.');
    end
    x=reshape(double(x),1,[]);palette=patworks.plotting.internal.colorMap('tab10');
    color=palette(1,:);if ~isempty(options.Color),color=patworks.plotting.internal.colorRgb(options.Color);end
    threshold=options.Threshold;
    if isempty(threshold) && field=="VIP",threshold=1;end
    if ~isempty(threshold) && ~isscalar(threshold)
        error('patworks:plotting:PlotThreshold','Threshold must be scalar.');
    end
    if isempty(options.Parent)
        fig=figure('Visible',char(options.Visible),'DefaultAxesColorOrder',palette, ...
            'Colormap',patworks.plotting.internal.colorMap('viridis'),'Color','white', ...
            'Units','pixels','Position',[100 100 1100 max(400,240*numel(components))]);
        patworks.plotting.internal.lightFigure(fig);
    else
        fig=options.Parent;
        if ~isscalar(fig) || ~isgraphics(fig,'figure')
            error('patworks:plotting:PlotFigure','Figure must be a live native figure handle.');
        end
    end
    S=patworks.plotting.Style;
    h=struct('Figure',fig,'Axes',gobjects(1,numel(components)), ...
        'Lines',{cell(1,numel(components))},'Intervals',{cell(1,numel(components))}, ...
        'Markers',{cell(1,numel(components))});
    layout=tiledlayout(fig,numel(components),1,'TileSpacing','compact','Padding','compact');
    for index=1:numel(components)
        component=components(index);ax=nexttile(layout);
        patworks.plotting.internal.styleAxes(ax,Mode="spectral",Compact=numel(components)>=3);
        hold(ax,'on');
        if options.Style=="band"
            interval=band(ax,x,lowerLimit(:,component),upperLimit(:,component),color);
            line=plot(ax,x,original(:,component),'-','Color',color,'LineWidth',options.LineWidth);
        else
            midpoint=(lowerLimit(:,component)+upperLimit(:,component))/2;
            half=(upperLimit(:,component)-lowerLimit(:,component))/2;
            interval=errorbar(ax,x,midpoint,half,half,'LineStyle','none','Color',color,'CapSize',3);
            line=plot(ax,x,original(:,component),'o-','Color',color,'LineWidth',options.LineWidth,'MarkerSize',3.5);
        end
        patworks.plotting.internal.attachDataTips(line, ...
            {'Lower CI',lowerLimit(:,component);'Upper CI',upperLimit(:,component)}, ...
            XLabel='Coordinate',YLabel=char(field));
        markers=gobjects(0);
        if options.ShowZero
            yline(ax,0,':','Color',patworks.plotting.internal.colorRgb(S.ZeroLineColor));
        end
        if ~isempty(threshold)
            yline(ax,threshold,'--','Color',palette(4,:),'LineWidth',1.3);
            if options.Highlight
                beyond=lowerLimit(:,component)>threshold;
                crossing=original(:,component)>threshold & ~beyond;
                markers=[plot(ax,x(beyond),original(beyond,component),'.','Color',palette(4,:),'MarkerSize',13); ...
                    plot(ax,x(crossing),original(crossing,component),'o','Color',palette(4,:),'MarkerSize',5.5)];
            end
        elseif options.Highlight && field~="Scores"
            % No threshold: mark the variables whose interval excludes zero.
            excludesZero=lowerLimit(:,component)>0 | upperLimit(:,component)<0;
            markers=plot(ax,x(excludesZero),original(excludesZero,component),'.', ...
                'Color',color,'MarkerSize',11,'HandleVisibility','off');
        end
        if field=="Scores" && isfield(results,'ScoreGlobalLimits')
            if isfinite(results.ScoreGlobalLimits.Lower(component))
                yline(ax,results.ScoreGlobalLimits.Lower(component),'-.','Color',[.5 .5 .5]);
            end
            if isfinite(results.ScoreGlobalLimits.Upper(component))
                yline(ax,results.ScoreGlobalLimits.Upper(component),'-.','Color',[.5 .5 .5]);
            end
        end
        bandLabel = upperText(results.Method);
        if options.BandType=="simultaneous"
            bandLabel = "Simultaneous sup-t";
        end
        title(ax,sprintf('%s %d (%g%% %s, %d valid fits)',char(field),component, ...
            100*results.Confidence,bandLabel,results.NumValid), ...
            'FontName',S.FontName,'FontWeight','bold','Interpreter','none');
        if index==numel(components)
            if field=="Scores",xlabel(ax,'Sample','FontName',S.FontName);
            elseif isfield(results,'XAxisLabel'),xlabel(ax,results.XAxisLabel,'FontName',S.FontName,'Interpreter','none');
            else,xlabel(ax,'Spectral Variable','FontName',S.FontName);end
        end
        h.Axes(index)=ax;h.Lines{index}=line;
        h.Intervals{index}=interval;h.Markers{index}=markers;
    end
end
function handles=band(ax,x,lo,hi,color)
    valid=isfinite(lo) & isfinite(hi);edges=diff([false;valid(:);false]);
    first=find(edges==1);last=find(edges==-1)-1;handles=gobjects(numel(first),1);
    for segment=1:numel(first)
        rows=first(segment):last(segment);
        handles(segment)=patch(ax,[x(rows) fliplr(x(rows))], ...
            [lo(rows).' fliplr(hi(rows).')],color,'FaceAlpha',.2,'EdgeColor','none');
    end
end
function value=upperText(value)
    value=char(upper(string(value)));
end
