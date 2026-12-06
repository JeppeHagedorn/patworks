classdef (Abstract) LinkedDiagnosticsView < handle
    %LinkedDiagnosticsView - Share diagnostic sample interactions
    %   Internal base for fixed diagnostic snapshots. Selection identities
    %   use cohort and original row; displayed sample IDs may repeat.
    %
    %   See also patworks.plotting.LatentDiagnosticsPlot
    properties (SetAccess=protected)
        Components=[] % Available cumulative component counts
        Component=[] % Currently displayed cumulative count
        Selection=struct('Cohort',{},'SampleID',{},'OriginalRow',{}, ...
            'InputRow',{},'CohortRow',{}) % Stable selected observations
        Figure=gobjects(0) % Current caller or owned figure
        Axes=gobjects(0) % Current linked axes
    end
    properties (Access=protected)
        Diagnostics=struct()
        Cohorts=struct()
        PanelCount=3
        WindowTitle="Latent diagnostics"
        ComponentLabel="Component"
        TagPrefix="LatentDiagnostics"
        Colors=[]
        Graphics=gobjects(0)
        SelectionGraphics=gobjects(0)
        OwnedFigures=gobjects(0)
        Controls=gobjects(0)
        AutomaticLabels=strings(0,3)
    end
    events
        SelectionChanged % Stable selected identities have changed
        ComponentChanged % Displayed cumulative component has changed
    end
    methods
        function data=getData(obj)
            %getData - Return the diagnostic snapshot and display state
            %   DATA = getData(OBJ) never refits the supplied model.
            data=obj.Diagnostics;
            data.Component=obj.Component;
            data.Selection=obj.Selection;
            data.SampleMap=obj.getSampleMap();
        end

        function map=getSampleMap(obj)
            %getSampleMap - Return all cohort and source-row identities
            %   MAP = getSampleMap(OBJ) includes repeated sample names.
            names=["Calibration","Test","Validation"];
            cohort=strings(0,1); ids=strings(0,1); rows=zeros(0,1);
            inputRows=zeros(0,1); cohortRows=zeros(0,1);
            for name=names
                item=obj.Cohorts.(name);
                n=numel(item.OriginalRows);
                cohort=[cohort;repmat(lower(name),n,1)]; %#ok<AGROW>
                ids=[ids;item.SampleIDs]; %#ok<AGROW>
                rows=[rows;item.OriginalRows]; %#ok<AGROW>
                inputRows=[inputRows;item.InputRows]; %#ok<AGROW>
                cohortRows=[cohortRows;(1:n).']; %#ok<AGROW>
            end
            map=table(cohort,ids,rows,inputRows,cohortRows,'VariableNames', ...
                {'Cohort','SampleID','OriginalRow','InputRow','CohortRow'});
        end

        function selected=selectSamples(obj,identities,originalRows)
            %selectSamples - Select IDs or explicit cohort-row identities
            %   T = selectSamples(OBJ,IDS) requires unambiguous sample IDs.
            %   T = selectSamples(OBJ,COHORT,ROWS) selects original rows.
            %   T = selectSamples(OBJ,S) accepts a struct array containing
            %   Cohort and OriginalRow for atomic mixed-cohort selection.
            %   Empty IDs or an empty struct clear the current selection.
            arguments
                obj
                identities
                originalRows=[]
            end
            map=obj.getSampleMap();
            positions=zeros(0,1);
            if nargin>=3
                name=cohortName(identities);
                wanted=sourceRows(originalRows,[]);
                for row=reshape(wanted,1,[])
                    found=find(map.Cohort==lower(name) & map.OriginalRow==row);
                    positions(end+1,1)=requireUnique(found); %#ok<AGROW>
                end
            elseif isstruct(identities)
                if ~isempty(identities) && ~all(isfield(identities,{'Cohort','OriginalRow'}))
                    error('patworks:plotting:DiagnosticSelection', ...
                        'Selection structs require Cohort and OriginalRow.');
                end
                for index=1:numel(identities)
                    name=cohortName(identities(index).Cohort);
                    row=sourceRows(identities(index).OriginalRow,1);
                    positions(end+1,1)=requireUnique(find( ...
                        map.Cohort==lower(name) & map.OriginalRow==row)); %#ok<AGROW>
                end
            elseif ~isempty(identities)
                wanted=sampleIDs(identities,[]);
                for id=reshape(wanted,1,[])
                    positions(end+1,1)=requireUnique(find(map.SampleID==id)); %#ok<AGROW>
                end
            end
            positions=unique(positions,'stable');
            requested=emptySelection();
            for index=reshape(positions,1,[])
                requested(end+1)=table2struct(map(index,:)); %#ok<AGROW>
            end
            obj.Selection=requested;
            obj.updateSelectionGraphics();
            notify(obj,'SelectionChanged');
            selected=obj.exportSelected();
        end

        function selected=exportSelected(obj,file)
            %exportSelected - Return selected identities and current values
            %   T = exportSelected(OBJ) returns a table without creating a
            %   figure. T = exportSelected(OBJ,FILE) also writes a CSV file.
            arguments
                obj
                file {mustBeTextScalar}=""
            end
            map=obj.getSampleMap();
            selected=map([],:);
            for index=1:numel(obj.Selection)
                entry=obj.Selection(index);
                row=find(map.Cohort==entry.Cohort & map.OriginalRow==entry.OriginalRow,1);
                selected=[selected;map(row,:)]; %#ok<AGROW>
            end
            selected.Component=repmat(obj.Component,height(selected),1);
            selected=[selected,obj.selectedValues(selected)];
            if strlength(string(file))>0, writetable(selected,file); end
        end

        function setComponent(obj,component)
            %setComponent - Display an available cumulative component count
            %   setComponent(OBJ,K) preserves selected sample identities.
            arguments
                obj
                component (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative}
            end
            if ~ismember(component,obj.Components)
                error('patworks:plotting:DiagnosticComponent', ...
                    'Choose an available cumulative component count.');
            end
            if isequal(obj.Component,double(component)), return; end
            obj.Component=double(component);
            obj.redraw();
            obj.updateControls();
            notify(obj,'ComponentChanged');
        end

        function [fig,ax]=show(obj,options)
            %show - Create a light diagnostic figure with component controls
            %   [FIG,AX] = SHOW(OBJ,Visible="off") supports headless export.
            %   Left/right arrows change component; Home/End jump to ends.
            arguments
                obj
                options.Visible {patworks.internal.mustBeOnOff} = "on"
                options.Title {mustBeTextScalar}=""
                options.FigSize {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive}=[14 5.6]
            end
            options.Visible = patworks.internal.onOff(options.Visible);
            if ~isvector(options.FigSize) || numel(options.FigSize)~=2
                error('patworks:plotting:InvalidFigureSize','FigSize must contain width and height.');
            end
            titleText=string(options.Title);
            if strlength(titleText)==0, titleText=obj.WindowTitle; end
            fig=figure('Visible',options.Visible,'Color','white','Units','inches', ...
                'Position',[.5 .8 reshape(options.FigSize,1,2)], ...
                'Name',titleText,'NumberTitle','off', ...
                'DefaultAxesColorOrder',patworks.plotting.internal.colorMap('tab10'), ...
                'Colormap',patworks.plotting.internal.colorMap('viridis'));
            patworks.plotting.internal.lightFigure(fig);
            obj.OwnedFigures(end+1)=fig;
            panel=uipanel(fig,'Units','normalized','Position',[0 .17 1 .83], ...
                'BorderType','none','BackgroundColor','white');
            layout=tiledlayout(panel,1,obj.PanelCount,'TileSpacing','compact','Padding','compact');
            ax=gobjects(1,obj.PanelCount);
            for index=1:obj.PanelCount
                ax(index)=nexttile(layout);
                patworks.plotting.internal.styleAxes(ax(index),Mode="scatter",Compact=true);
            end
            S=patworks.plotting.Style;
            title(layout,titleText,'FontName',S.FontName,'FontSize',S.TitleFontSize, ...
                'FontWeight','bold','Interpreter','none');
            obj.render(ax);
            obj.makeControls(fig);
            fig.WindowKeyPressFcn=@(~,event) obj.navigate(event);
            obj.updateControls();
        end

        function [fig,ax]=render(obj,ax)
            %render - Draw into caller axes while retaining caller graphics
            %   [FIG,AX] = render(OBJ,AX) requires one axes per panel. It
            %   retains axes palettes, colormaps, labels and hold states.
            %   Caller figures receive no controls or keyboard callbacks.
            arguments
                obj
                ax
            end
            if ~isvector(ax) || numel(ax)~=obj.PanelCount || ...
                    ~all(isgraphics(ax,'axes')) || numel(unique(ax))~=obj.PanelCount
                error('patworks:plotting:InvalidAxes','Supply distinct axes, one per diagnostic panel.');
            end
            fig=ancestor(ax(1),'figure');
            if any(arrayfun(@(item) ancestor(item,'figure')~=fig,ax))
                error('patworks:plotting:InvalidAxes','All diagnostic axes must share a figure.');
            end
            if ~isequal(obj.Figure,fig)
                deleteValid(obj.Controls); obj.Controls=gobjects(0);
                owned=obj.OwnedFigures(isgraphics(obj.OwnedFigures,'figure'));
                close(owned(owned~=fig));
                obj.OwnedFigures=obj.OwnedFigures(isgraphics(obj.OwnedFigures,'figure'));
            end
            labels=strings(obj.PanelCount,3);
            for index=1:numel(ax)
                previous=find(obj.Axes==ax(index),1);
                if ~isempty(previous), labels(index,:)=obj.AutomaticLabels(previous,:); end
            end
            deleteValid(obj.SelectionGraphics); obj.SelectionGraphics=gobjects(0);
            deleteValid(obj.Graphics); obj.Graphics=gobjects(0);
            obj.Axes=reshape(ax,1,[]); obj.Figure=fig;
            obj.AutomaticLabels=labels;
            obj.redraw();
        end

        function closeFigures(obj)
            %closeFigures - Close figures created by this viewer only
            %   Caller-supplied figures and their graphics remain open.
            figures=obj.OwnedFigures(isgraphics(obj.OwnedFigures,'figure'));
            close(figures);
            obj.OwnedFigures=gobjects(0);
        end

        function delete(obj)
            %delete - Remove owned graphics and close owned figures
            deleteValid(obj.SelectionGraphics);
            deleteValid(obj.Graphics);
            deleteValid(obj.Controls);
            obj.closeFigures();
        end
    end
    methods (Access=protected)
        function initialize(obj,counts,valid,initial,countsByCohort,ids,rows,metadata,colors)
            obj.Components=reshape(double(counts),1,[]);
            if isempty(obj.Components)
                error('patworks:plotting:DiagnosticComponent','No component counts are available.');
            end
            if isempty(initial)
                index=find(valid,1,'last');
                if isempty(index), index=numel(counts); end
                obj.Component=obj.Components(index);
            else
                if ~isnumeric(initial) || ~isreal(initial) || ~isscalar(initial) || ...
                        ~isfinite(initial) || ~ismember(initial,obj.Components)
                    error('patworks:plotting:DiagnosticComponent','InitialComponent must be an available count.');
                end
                obj.Component=double(initial);
            end
            if ~isempty(colors) && (~isnumeric(colors) || ~isreal(colors) || ...
                    ~isequal(size(colors),[3 3]) || any(~isfinite(colors) | colors<0 | colors>1,'all'))
                error('patworks:plotting:DiagnosticColors','Colors must be three finite RGB rows in [0,1].');
            end
            obj.Colors=double(colors);
            names=["Calibration","Test","Validation"];
            for index=1:3
                n=countsByCohort(index);
                id=ids{index}; original=rows{index}; meta=metadata{index};
                if isempty(id) && isfield(meta,'SampleIDs'), id=meta.SampleIDs; end
                if isempty(original) && isfield(meta,'OriginalRows'), original=meta.OriginalRows; end
                if isempty(original), original=(1:n).'; end
                original=sourceRows(original,n);
                if numel(unique(original))~=n
                    error('patworks:plotting:DiagnosticRows','OriginalRows must be distinct within each cohort.');
                end
                if isempty(id), id=lower(names(index))+"-"+string(original); end
                id=sampleIDs(id,n);
                obj.Cohorts.(names(index))=struct('SampleIDs',id, ...
                    'OriginalRows',original,'InputRows',(1:n).');
            end
        end

        function index=componentIndex(obj)
            index=find(obj.Components==obj.Component,1);
        end

        function redraw(obj)
            if numel(obj.Axes)~=obj.PanelCount || ~all(isgraphics(obj.Axes,'axes')), return; end
            deleteValid(obj.SelectionGraphics); obj.SelectionGraphics=gobjects(0);
            deleteValid(obj.Graphics); obj.Graphics=gobjects(0);
            S=patworks.plotting.Style;
            names=["Calibration","Test","Validation"];
            markers={'o','s','^'};
            descriptions=obj.axisDescriptions();
            for panel=1:obj.PanelCount
                ax=obj.Axes(panel); previous=ax.NextPlot;
                cleanup=onCleanup(@() restoreNextPlot(ax,previous));
                patworks.plotting.internal.styleAxes(ax,Mode="scatter",Compact=true);
                hold(ax,'on');
                pointCount=0;
                for index=1:3
                    [x,y]=obj.coordinates(names(index),panel);
                    valid=isfinite(x) & isfinite(y);
                    if ~any(valid), continue; end
                    identity=obj.Cohorts.(names(index));
                    palette=ax.ColorOrder;
                    color=palette(mod(index-1,size(palette,1))+1,:);
                    if ~isempty(obj.Colors), color=obj.Colors(index,:); end
                    points=scatter(ax,x(valid),y(valid),46,color,markers{index},'filled', ...
                        'MarkerFaceAlpha',0.82,'MarkerEdgeColor','white','LineWidth',0.55, ...
                        'DisplayName',names(index),'Tag',obj.TagPrefix+names(index)+"Panel"+panel);
                    points.UserData=struct('Cohort',lower(names(index)), ...
                        'CohortRows',find(valid),'OriginalRows',identity.OriginalRows(valid), ...
                        'SampleIDs',identity.SampleIDs(valid),'Component',obj.Component);
                    points.ButtonDownFcn=@(source,event) obj.clicked(source,event);
                    tips=points.DataTipTemplate.DataTipRows;
                    tips(end+1)=dataTipTextRow('Cohort',repmat(lower(names(index)),nnz(valid),1));
                    tips(end+1)=dataTipTextRow('Sample',identity.SampleIDs(valid));
                    tips(end+1)=dataTipTextRow('Original row',identity.OriginalRows(valid));
                    points.DataTipTemplate.DataTipRows=tips;
                    points.DataTipTemplate.Interpreter='none';
                    obj.Graphics(end+1)=points;
                    pointCount=pointCount+nnz(valid);
                end
                obj.Graphics=[obj.Graphics,reshape(obj.drawReferences(ax,panel),1,[])];
                if pointCount==0
                    obj.Graphics(end+1)=text(ax,.5,.5,obj.emptyMessage(), ...
                        'Units','normalized','HorizontalAlignment','center', ...
                        'FontName',S.FontName,'Interpreter','none','Tag',obj.TagPrefix+"Undefined");
                end
                if isempty(ax.Legend) && pointCount>0 && panel==1
                    obj.Graphics(end+1)=patworks.plotting.internal.enableInteractiveLegend( ...
                        ax,'Location','best');
                end
                labels={ax.XLabel,ax.YLabel,ax.Title};
                for field=1:3
                    if isempty(labels{field}.String) || ...
                            isequal(string(labels{field}.String),obj.AutomaticLabels(panel,field))
                        labels{field}.String=descriptions(panel,field);
                        labels{field}.FontName=S.FontName;
                        if field==3, labels{field}.FontWeight='bold'; end
                        labels{field}.Interpreter='none';
                        obj.AutomaticLabels(panel,field)=descriptions(panel,field);
                    end
                end
                clear cleanup
            end
            obj.updateSelectionGraphics();
        end

        function message=emptyMessage(~)
            message="No defined diagnostic values for this component";
        end

        function makeControls(obj,fig)
            S=patworks.plotting.Style;
            obj.Controls=obj.Controls(isgraphics(obj.Controls));
            barBg=[0.97 0.98 0.99];
            obj.Controls(end+1)=uipanel(fig,'Units','normalized','Position',[0 0 1 .17], ...
                'BorderType','line','HighlightColor',[0.84 0.87 0.90],'BackgroundColor',barBg);
            obj.Controls(end+1)=uicontrol(fig,'Style','text','Units','normalized', ...
                'Position',[.02 .095 .12 .055],'String',obj.ComponentLabel, ...
                'FontName',S.FontName,'FontSize',10,'FontWeight','bold', ...
                'BackgroundColor',barBg,'HorizontalAlignment','left');
            obj.Controls(end+1)=uicontrol(fig,'Style','popupmenu','Units','normalized', ...
                'Position',[.145 .098 .09 .058],'String',cellstr(string(obj.Components)), ...
                'FontName',S.FontName,'FontSize',10, ...
                'Value',obj.componentIndex(),'Tag',obj.TagPrefix+"ComponentSelector", ...
                'Callback',@(source,~) obj.setComponent(obj.Components(source.Value)));
            obj.Controls(end+1)=uicontrol(fig,'Style','pushbutton','Units','normalized', ...
                'Position',[.245 .098 .07 .058],'String','◀ Prev','FontName',S.FontName,'FontSize',10, ...
                'Tag',obj.TagPrefix+"Previous",'Callback',@(~,~) obj.step(-1));
            obj.Controls(end+1)=uicontrol(fig,'Style','pushbutton','Units','normalized', ...
                'Position',[.32 .098 .07 .058],'String','Next ▶','FontName',S.FontName,'FontSize',10, ...
                'Tag',obj.TagPrefix+"Next",'Callback',@(~,~) obj.step(1));
            obj.Controls(end+1)=uicontrol(fig,'Style','pushbutton','Units','normalized', ...
                'Position',[.73 .098 .09 .058],'String','Clear','FontName',S.FontName,'FontSize',10, ...
                'Tag',obj.TagPrefix+"Clear",'Callback',@(~,~) obj.selectSamples([]));
            obj.Controls(end+1)=uicontrol(fig,'Style','pushbutton','Units','normalized', ...
                'Position',[.83 .098 .15 .058],'String','Export CSV...','FontName',S.FontName,'FontSize',10, ...
                'Tag',obj.TagPrefix+"Export",'Callback',@(~,~) obj.exportDialog());
            obj.Controls(end+1)=uicontrol(fig,'Style','text','Units','normalized', ...
                'Position',[.02 .015 .96 .062],'String','', ...
                'FontName',S.FontName,'FontSize',9.5,'ForegroundColor',[0.25 0.30 0.36], ...
                'Tag',obj.TagPrefix+"Status",'BackgroundColor',barBg, ...
                'HorizontalAlignment','left');
        end

        function updateControls(obj)
            controls=obj.Controls(isgraphics(obj.Controls));
            selector=findobj(controls,'Tag',obj.TagPrefix+"ComponentSelector");
            set(selector,'Value',obj.componentIndex());
            status=findobj(controls,'Tag',obj.TagPrefix+"Status");
            message=sprintf('%d selected. Click a point; Shift-click toggles. Left/right: component. Home/End: first/last.', ...
                numel(obj.Selection));
            set(status,'String',message);
        end

        function updateSelectionGraphics(obj)
            deleteValid(obj.SelectionGraphics); obj.SelectionGraphics=gobjects(0);
            if numel(obj.Axes)~=obj.PanelCount || ~all(isgraphics(obj.Axes,'axes'))
                obj.updateControls(); return
            end
            for panel=1:obj.PanelCount
                ax=obj.Axes(panel); previous=ax.NextPlot;
                cleanup=onCleanup(@() restoreNextPlot(ax,previous));
                hold(ax,'on');
                for index=1:numel(obj.Selection)
                    entry=obj.Selection(index);
                    [x,y]=obj.coordinates(cohortName(entry.Cohort),panel);
                    row=entry.CohortRow;
                    if ~isfinite(x(row)) || ~isfinite(y(row)), continue; end
                    obj.SelectionGraphics(end+1)=plot(ax,x(row),y(row),'o', ...
                        'MarkerSize',11,'LineWidth',1.7,'Color',[.12 .12 .12], ...
                        'LineStyle','none','HitTest','off','PickableParts','none', ...
                        'HandleVisibility','off','Tag',obj.TagPrefix+"Selected");
                end
                clear cleanup
            end
            obj.updateControls();
        end
    end
    methods (Access=private)
        function clicked(obj,source,event)
            if ~isgraphics(source), return; end
            mapping=source.UserData;
            if eventHas(event,'DataIndex')
                index=event.DataIndex;
            else
                point=source.Parent.CurrentPoint(1,:);
                if eventHas(event,'IntersectionPoint'), point=event.IntersectionPoint; end
                scale=[diff(source.Parent.XLim),diff(source.Parent.YLim)];
                scale(scale<=0 | ~isfinite(scale))=1;
                distances=((source.XData(:)-point(1))/scale(1)).^2+ ...
                    ((source.YData(:)-point(2))/scale(2)).^2;
                [~,index]=min(distances);
            end
            if ~isnumeric(index) || ~isreal(index) || ~isscalar(index) || ...
                    ~isfinite(index) || index<1 || fix(index)~=index || ...
                    index>numel(mapping.CohortRows), return; end
            row=mapping.OriginalRows(index);
            entry=struct('Cohort',mapping.Cohort,'OriginalRow',row);
            extend=isgraphics(obj.Figure,'figure') && string(obj.Figure.SelectionType)=="extend";
            if eventHas(event,'SelectionType'), extend=string(event.SelectionType)=="extend"; end
            if extend
                selected=obj.Selection;
                same=[];
                if ~isempty(selected)
                    same=find([selected.Cohort]==mapping.Cohort & [selected.OriginalRow]==row,1);
                end
                if isempty(same)
                    map=obj.getSampleMap();
                    found=find(map.Cohort==mapping.Cohort & map.OriginalRow==row,1);
                    selected(end+1)=table2struct(map(found,:));
                else
                    selected(same)=[];
                end
                obj.selectSamples(selected);
            else
                obj.selectSamples(entry);
            end
        end

        function navigate(obj,event)
            if ~eventHas(event,'Key'), return; end
            switch string(event.Key)
                case "leftarrow", obj.step(-1);
                case "rightarrow", obj.step(1);
                case "home", obj.setComponent(obj.Components(1));
                case "end", obj.setComponent(obj.Components(end));
            end
        end

        function step(obj,direction)
            index=max(1,min(numel(obj.Components),obj.componentIndex()+direction));
            obj.setComponent(obj.Components(index));
        end

        function exportDialog(obj)
            [file,folder]=uiputfile('*.csv','Export selected diagnostic rows');
            if isequal(file,0), return; end
            obj.exportSelected(fullfile(folder,file));
        end
    end
    methods (Abstract,Access=protected)
        [x,y]=coordinates(obj,name,panel)
        labels=axisDescriptions(obj)
        handles=drawReferences(obj,ax,panel)
        values=selectedValues(obj,selection)
    end
end

function name=cohortName(value)
    if ~(ischar(value) && isrow(value)) && ~(isstring(value) && isscalar(value))
        error('patworks:plotting:DiagnosticCohort','Use calibration, test or validation.');
    end
    names=["Calibration","Test","Validation"];
    if strcmpi(value,'train'), value="calibration"; end
    if strcmpi(value,'val'), value="validation"; end
    index=find(strcmpi(value,names),1);
    if isempty(index), error('patworks:plotting:DiagnosticCohort','Unknown diagnostic cohort.'); end
    name=names(index);
end

function value=requireUnique(matches)
    if isempty(matches)
        error('patworks:plotting:UnknownDiagnosticSample','The requested sample is not in this view.');
    elseif numel(matches)>1
        error('patworks:plotting:AmbiguousDiagnosticSample', ...
            'Repeated sample IDs require an explicit cohort and original row.');
    end
    value=matches;
end

function rows=sourceRows(value,n)
    if ~isnumeric(value) || ~isreal(value) || (~isempty(value) && ~isvector(value)) || ...
            any(~isfinite(value) | value<1 | value>flintmax | fix(value)~=value,'all') || ...
            (~isempty(n) && numel(value)~=n)
        error('patworks:plotting:DiagnosticRows','OriginalRows must be positive exact integer indices matching observations.');
    end
    rows=double(value(:));
end

function ids=sampleIDs(value,n)
    if isnumeric(value) || islogical(value)
        if ~isreal(value) || any(~isfinite(value),'all')
            error('patworks:plotting:DiagnosticIDs','Numeric sample IDs must be finite and real.');
        end
        if isfloat(value), ids=compose('%.17g',value(:)); else, ids=string(value(:)); end
    elseif isstring(value) || iscellstr(value) || iscategorical(value) || ...
            (ischar(value) && isrow(value))
        if iscategorical(value) && any(isundefined(value),'all')
            error('patworks:plotting:DiagnosticIDs','Categorical sample IDs must be defined.');
        end
        ids=string(value);
    else
        error('patworks:plotting:DiagnosticIDs','Use finite numeric or nonmissing text sample IDs.');
    end
    if (~isempty(ids) && ~isvector(ids)) || (~isempty(n) && numel(ids)~=n) || ...
            any(ismissing(ids) | strlength(ids)==0,'all')
        error('patworks:plotting:DiagnosticIDs','Sample IDs must match observations and be nonempty.');
    end
    ids=ids(:);
end

function selection=emptySelection()
    selection=struct('Cohort',{},'SampleID',{},'OriginalRow',{},'InputRow',{},'CohortRow',{});
end

function yes=eventHas(event,name)
    yes=(isstruct(event) && isfield(event,name)) || (isobject(event) && isprop(event,name));
end

function deleteValid(handles)
    delete(handles(isgraphics(handles)));
end

function restoreNextPlot(ax,value)
    if isgraphics(ax,'axes'), ax.NextPlot=value; end
end
