classdef InnerRelationsPlot < patworks.plotting.Display & handle
    %InnerRelationsPlot - Plot PLS X scores against response scores, one panel per LV
    %   Lower-level interactive view used by the inspectors; for a standard
    %   figure use patworks.plot.innerRelation. OBJ = patworks.plotting.
    %   InnerRelationsPlot(T, U) holds X scores T and response scores U
    %   (samples by components, e.g. from patworks.inspector.
    %   plsInnerRelations) and OBJ.show() draws one panel per component with
    %   the calibration regression line. Click selects a sample in every
    %   panel; Shift-click toggles.
    %
    %   Options:
    %       XTestScores, YTestScores - test scores, drawn with the
    %                            calibration lines
    %       XValidationScores, YValidationScores - a third (validation) cohort
    %       Components         - score columns to draw (default all)
    %       ComponentNumbers   - model component numbers for the labels
    %       ColorBy, TestColorBy, ValidationColorBy, ColorMode, Colormap,
    %       ColorbarLabel ("Value") - point coloring (shared scale)
    %       Annotations, TestAnnotations, ValidationAnnotations - point labels
    %       SampleIDs, TestSampleIDs, ValidationSampleIDs - names for data tips
    %       OriginalRows, TestOriginalRows, ValidationOriginalRows - source rows
    %       ScoreDefinition    - text describing U (default
    %                            "Observed-response component scores")
    %       show also takes Visible, FigSize, Title, Columns (panels per
    %       row), ShowMetrics (true), ShowFit (true), ShareYLim (false)
    %       and SizeData (36)
    %
    %   Notes:
    %       getData returns the scores, line parameters and per-cohort
    %       statistics; these are descriptive, not cross-validation metrics.
    %       A NaN column marks an undefined response direction.
    %       XValScores= is a deprecated alias of XValidationScores= (warns once per session).
    %       YValScores= is a deprecated alias of YValidationScores= (warns once per session).
    %       ValColorBy= is a deprecated alias of ValidationColorBy= (warns once per session).
    %       ValAnnotations= is a deprecated alias of ValidationAnnotations= (warns once per session).
    %       ShowStatistics= (show, render) is a deprecated alias of ShowMetrics= (warns once per session).
    %       ValSampleIDs= is a deprecated alias of ValidationSampleIDs= (warns once per session).
    %       ValOriginalRows= is a deprecated alias of ValidationOriginalRows= (warns once per session).
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       model = fit(patworks.regression.PLS(NumComponents=3), cal.X, cal.Y);
    %       r = patworks.inspector.plsInnerRelations(model, cal.X, cal.Y);
    %       v = patworks.plotting.InnerRelationsPlot(r.XScores, r.YScores);
    %       v.show(Visible="off", ShareYLim=true);
    %       v.closeFigures();
    %
    %   See also patworks.plot.innerRelation, patworks.inspector.plsInnerRelations, patworks.inspector.PLSInspector
    properties (SetAccess=private)
        Components
        ComponentNumbers
        ScoreDefinition
        ColorbarLabel
        Selection=struct('Cohort',{},'SampleID',{},'OriginalRow',{}, ...
            'InputRow',{},'CohortRow',{})
    end
    properties (Access=private)
        Splits
        Colors
        ColorInfo
        SelectedColumns
        SampleMap=table()
        ScatterRecords=struct('Handle',{},'Cohort',{},'Rows',{})
        SelectedGraphics=gobjects(0)
        OwnedFigures=gobjects(0)
    end
    events
        SelectionChanged
    end
    methods
        function obj = InnerRelationsPlot(T,U,options)
            arguments
                T
                U
                options.Components = []
                options.ComponentNumbers = []
                options.XTestScores = []
                options.YTestScores = []
                options.XValidationScores = []
                options.XValScores   % deprecated alias of XValidationScores
                options.YValidationScores = []
                options.YValScores   % deprecated alias of YValidationScores
                options.ColorBy = []
                options.TestColorBy = []
                options.ValidationColorBy = []
                options.ValColorBy   % deprecated alias of ValidationColorBy
                options.ColorMode = []
                options.Colormap = []
                options.ColorbarLabel {mustBeTextScalar} = "Value"
                options.Annotations = []
                options.TestAnnotations = []
                options.ValidationAnnotations = []
                options.ValAnnotations   % deprecated alias of ValidationAnnotations
                options.SampleIDs = []
                options.TestSampleIDs = []
                options.ValidationSampleIDs = []
                options.ValSampleIDs   % deprecated alias of ValidationSampleIDs
                options.OriginalRows = []
                options.TestOriginalRows = []
                options.ValidationOriginalRows = []
                options.ValOriginalRows   % deprecated alias of ValidationOriginalRows
                options.ScoreDefinition {mustBeTextScalar} = "Observed-response component scores"
            end
            options = patworks.internal.deprecatedOption(options, "ValOriginalRows", "ValidationOriginalRows", "patworks.plotting.InnerRelationsPlot", []);
            options = patworks.internal.deprecatedOption(options, "ValSampleIDs", "ValidationSampleIDs", "patworks.plotting.InnerRelationsPlot", []);
            options = patworks.internal.deprecatedOption(options, "ValAnnotations", "ValidationAnnotations", "patworks.plotting.InnerRelationsPlot", []);
            options = patworks.internal.deprecatedOption(options, "ValColorBy", "ValidationColorBy", "patworks.plotting.InnerRelationsPlot", []);
            options = patworks.internal.deprecatedOption(options, "YValScores", "YValidationScores", "patworks.plotting.InnerRelationsPlot", []);
            options = patworks.internal.deprecatedOption(options, "XValScores", "XValidationScores", "patworks.plotting.InnerRelationsPlot", []);
            [T,U] = scorePair(T,U,[],false);
            count = size(T,2);
            columns = options.Components;
            if isempty(columns), columns = 1:count; end
            numbers = options.ComponentNumbers;
            if isempty(numbers), numbers = 1:count; end
            validIndices(columns,count);
            validIndices(numbers,inf);
            if numel(numbers)~=count
                error('patworks:plotting:InvalidComponents', ...
                    'ComponentNumbers must label every input score column.');
            end
            obj.SelectedColumns = reshape(double(columns),1,[]);
            obj.ComponentNumbers = reshape(double(numbers),1,[]);
            obj.Components = obj.ComponentNumbers(obj.SelectedColumns);
            obj.ScoreDefinition = string(options.ScoreDefinition);
            obj.ColorbarLabel = string(options.ColorbarLabel);
            obj.Splits.Calibration = splitData(T,U,options.Annotations,options.SampleIDs);
            [XT,UT] = scorePair(options.XTestScores,options.YTestScores,count,true);
            [XV,UV] = scorePair(options.XValidationScores,options.YValidationScores,count,true);
            obj.Splits.Test = splitData(XT,UT,options.TestAnnotations,options.TestSampleIDs);
            obj.Splits.Validation = splitData(XV,UV,options.ValidationAnnotations,options.ValidationSampleIDs);
            obj.SampleMap=innerSampleMap(obj.Splits, ...
                {options.OriginalRows,options.TestOriginalRows,options.ValidationOriginalRows});
            obj.Splits.Calibration.Statistics = relationStats(T,U,[]);
            obj.Splits.Test.Statistics = relationStats(XT,UT,obj.Splits.Calibration.Statistics);
            obj.Splits.Validation.Statistics = relationStats(XV,UV,obj.Splits.Calibration.Statistics);
            values = {options.ColorBy,options.TestColorBy,options.ValidationColorBy};
            names = {'Calibration','Test','Validation'};
            pooled = [];
            counts = zeros(1,3);
            for index=1:3
                counts(index) = numel(values{index});
                if ~isempty(values{index})
                    patworks.plotting.internal.coloring(values{index}, ...
                        size(obj.Splits.(names{index}).XScores,1),options.ColorMode,options.Colormap);
                    pooled = [pooled;values{index}(:)]; %#ok<AGROW>
                end
            end
            obj.ColorInfo = patworks.plotting.internal.coloring( ...
                pooled,numel(pooled),options.ColorMode,options.Colormap);
            if isempty(options.Colormap) && ~obj.ColorInfo.IsCategorical
                obj.ColorInfo = patworks.plotting.internal.coloring( ...
                    pooled,numel(pooled),options.ColorMode,'viridis');
            elseif isempty(options.Colormap) && obj.ColorInfo.IsCategorical
                palette = patworks.plotting.internal.colorMap('tab10');
                colorRows = mod(obj.ColorInfo.Groups-1,size(palette,1))+1;
                obj.ColorInfo.Colors = palette(colorRows,:);
            end
            first = 0;
            for index=1:3
                rows = first+(1:counts(index));
                obj.Colors.(names{index}) = struct('Values',values(index), ... % one cell: a cellstr must not expand the struct
                    'RGB',obj.ColorInfo.Colors(rows,:),'Groups',[]);
                if obj.ColorInfo.IsCategorical
                    obj.Colors.(names{index}).Groups = obj.ColorInfo.Groups(rows);
                end
                first = first+counts(index);
            end
        end

        function data = getData(obj)
            %getData - Return displayed quantities and calibration-only fits
            %   DATA = getData(OBJ) preserves original component labels.
            data = struct('Components',obj.Components,'ScoreDefinition',obj.ScoreDefinition, ...
                'Selection',obj.Selection);
            names = fieldnames(obj.Splits);
            for index=1:numel(names)
                item = obj.Splits.(names{index});
                item.XScores = item.XScores(:,obj.SelectedColumns);
                item.YScores = item.YScores(:,obj.SelectedColumns);
                item.Statistics = item.Statistics(obj.SelectedColumns);
                data.(names{index}) = item;
            end
        end

        function map=getSampleMap(obj)
            %getSampleMap - Return stable cohort and source-row identities
            %   MAP = getSampleMap(OBJ) describes every supplied sample.
            %
            %   See also selectSamples, exportSelected
            map=obj.SampleMap;
        end

        function selected=selectSamples(obj,identities,originalRows)
            %selectSamples - Select sample IDs or explicit cohort row keys
            %   T = selectSamples(OBJ,IDS) selects unambiguous sample IDs.
            %   T = selectSamples(OBJ,COHORT,ROWS) selects source rows.
            %   T = selectSamples(OBJ,KEYS) accepts selection structures.
            %
            %   See also getSampleMap, exportSelected
            arguments
                obj
                identities
                originalRows=[]
            end
            if nargin>=3
                rows=innerRequestedRows(obj.SampleMap,identities,originalRows);
            elseif isstruct(identities)
                rows=zeros(numel(identities),1);
                for index=1:numel(identities)
                    if ~isfield(identities,'Cohort') || ~isfield(identities,'OriginalRow') || ...
                            ~isscalar(identities(index).OriginalRow)
                        error('patworks:plotting:UnknownDiagnosticSample','Selection keys need Cohort and one OriginalRow.');
                    end
                    rows(index)=innerRequestedRows(obj.SampleMap, ...
                        identities(index).Cohort,identities(index).OriginalRow);
                end
            elseif isempty(identities)
                rows=zeros(0,1);
            else
                ids=string(identities);ids=ids(:);rows=zeros(numel(ids),1);
                for index=1:numel(ids)
                    found=find(obj.SampleMap.SampleID==ids(index));
                    if isempty(found)
                        error('patworks:plotting:UnknownDiagnosticSample','The sample ID is absent.');
                    elseif numel(found)>1
                        error('patworks:plotting:AmbiguousDiagnosticSample', ...
                            'Select this sample by cohort and original row.');
                    end
                    rows(index)=found;
                end
            end
            rows=unique(rows,'stable');
            selection=table2struct(obj.SampleMap(rows,:)).';
            if isempty(selection)
                selection=struct('Cohort',{},'SampleID',{},'OriginalRow',{},'InputRow',{},'CohortRow',{});
            end
            changed=~isequal(obj.Selection,selection);
            obj.Selection=selection;obj.updateSelectedGraphics();
            if changed,notify(obj,'SelectionChanged');end
            selected=obj.exportSelected();
        end

        function selected=exportSelected(obj)
            %exportSelected - Return selected score pairs for each component
            %   T = exportSelected(OBJ) returns one row per selected sample
            %   and displayed component, without changing fitted lines.
            %
            %   See also selectSamples, getSampleMap
            count=numel(obj.Selection)*numel(obj.Components);
            cohort=strings(count,1);id=cohort;source=zeros(count,1);
            inputRows=source;component=source;t=source;u=source;position=0;
            for sample=1:numel(obj.Selection)
                entry=obj.Selection(sample);split=obj.Splits.(innerSplitName(entry.Cohort));
                for column=obj.SelectedColumns
                    position=position+1;cohort(position)=entry.Cohort;id(position)=entry.SampleID;
                    source(position)=entry.OriginalRow;inputRows(position)=entry.InputRow;
                    component(position)=obj.ComponentNumbers(column);
                    t(position)=split.XScores(entry.CohortRow,column);
                    u(position)=split.YScores(entry.CohortRow,column);
                end
            end
            selected=table(cohort,id,source,inputRows,component,t,u, ...
                VariableNames={'Cohort','SampleID','OriginalRow','InputRow','Component','XScore','YScore'});
        end

        function closeFigures(obj)
            %closeFigures - Close only figures created by this display
            %   closeFigures(OBJ) leaves caller-provided figures open.
            %
            %   See also show, render
            close(obj.OwnedFigures(isgraphics(obj.OwnedFigures,'figure')));
            obj.OwnedFigures=gobjects(0);
        end

        function [fig,ax] = show(obj,options)
            %show - Create a labelled overview of all selected components
            %   [FIG,AX] = SHOW(OBJ,Columns=N) sets the overview width.
            arguments
                obj
                options.Visible {patworks.internal.mustBeOnOff} = "on"
                options.FigSize {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = []
                options.Title {mustBeTextScalar} = "PLS inner relations"
                options.Columns (1,1) {mustBeNumeric,mustBeReal,mustBeInteger,mustBeNonnegative} = 0
                options.ShowMetrics (1,1) {mustBeA(options.ShowMetrics,'logical')} = true
                options.ShowStatistics (1,1) {mustBeA(options.ShowStatistics,'logical')}   % deprecated alias of ShowMetrics
                options.ShowFit (1,1) {mustBeA(options.ShowFit,'logical')} = true
                options.ShareYLim (1,1) {mustBeA(options.ShareYLim,'logical')} = false
                options.SizeData (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = 36
            end
            options = patworks.internal.deprecatedOption(options, "ShowStatistics", "ShowMetrics", "patworks.plotting.InnerRelationsPlot.show", true);
            options.Visible = patworks.internal.onOff(options.Visible);
            columns = options.Columns;
            if columns==0, columns = min(3,ceil(sqrt(numel(obj.Components)))); end
            rows = ceil(numel(obj.Components)/columns);
            dimensions = options.FigSize;
            if isempty(dimensions), dimensions = [max(5,4.3*columns),max(4.5,3.8*rows+1)]; end
            if numel(dimensions)~=2
                error('patworks:plotting:InvalidFigureSize','FigSize must have two values.');
            end
            fig = figure('DefaultAxesColorOrder',patworks.plotting.internal.colorMap('tab10'), ...
                'Colormap',patworks.plotting.internal.colorMap('viridis'), ...
                'Visible',options.Visible,'Color','white', ...
                'Units','inches','Position',[.8 .8 reshape(dimensions,1,2)], ...
                'Name',options.Title,'NumberTitle','off');
            patworks.plotting.internal.lightFigure(fig);
            obj.OwnedFigures(end+1)=fig;
            layout = tiledlayout(fig,rows,columns,'TileSpacing','compact','Padding','compact');
            ax = gobjects(1,numel(obj.Components));
            for index=1:numel(ax), ax(index) = nexttile(layout); end
            obj.render(ax,ShowMetrics=options.ShowMetrics, ...
                ShowFit=options.ShowFit,ShareYLim=options.ShareYLim,SizeData=options.SizeData);
            title(layout,string(options.Title)+newline+obj.ScoreDefinition, ...
                'Interpreter','none','FontSize',12,'FontWeight','bold');
        end

        function [fig,axesHandles] = render(obj,axesHandles,options)
            %render - Draw selected relations in matching caller axes
            %   [FIG,AX] = render(OBJ,AX) preserves existing axis labels and
            %   each axes hold state. Existing graphics are retained.
            arguments
                obj
                axesHandles
                options.ShowMetrics (1,1) {mustBeA(options.ShowMetrics,'logical')} = true
                options.ShowStatistics (1,1) {mustBeA(options.ShowStatistics,'logical')}   % deprecated alias of ShowMetrics
                options.ShowFit (1,1) {mustBeA(options.ShowFit,'logical')} = true
                options.ShareYLim (1,1) {mustBeA(options.ShareYLim,'logical')} = false
                options.SizeData (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = 36
            end
            options = patworks.internal.deprecatedOption(options, "ShowStatistics", "ShowMetrics", "patworks.plotting.InnerRelationsPlot.render", true);
            if ~isvector(axesHandles) || numel(axesHandles)~=numel(obj.Components) || ...
                    ~all(isgraphics(axesHandles,'axes'))
                error('patworks:plotting:InvalidAxes','Provide one axes per selected component.');
            end
            fig = ancestor(axesHandles(1),'figure');
            for index=1:numel(axesHandles)
                ax = axesHandles(index);
                if ancestor(ax,'figure')~=fig
                    error('patworks:plotting:InvalidAxes','All axes must share one figure.');
                end
                held = ishold(ax);
                cleanup = onCleanup(@() restoreHold(ax,held));
                hold(ax,'on');
                column = obj.SelectedColumns(index);
                palette = patworks.plotting.internal.colorMap('tab10');
                obj.drawSplit(ax,'Calibration',column,'o',palette(1,:),options.SizeData);
                obj.drawSplit(ax,'Test',column,'s',palette(2,:),options.SizeData+4);
                obj.drawSplit(ax,'Validation',column,'^',palette(3,:),options.SizeData+4);
                statistics = obj.Splits.Calibration.Statistics(column);
                if options.ShowFit && isfinite(statistics.Slope)
                    extent = obj.xExtent(column);
                    plot(ax,extent,statistics.Intercept+statistics.Slope*extent, ...
                        'k--','LineWidth',1.3,'DisplayName','Calibration fit', ...
                        'Tag','InnerRelationsCalibrationFit');
                end
                if options.ShowMetrics
                    obj.drawStatistics(ax,column);
                end
                S = patworks.plotting.Style;
                patworks.plotting.internal.styleAxes(ax,Mode="scatter",Compact=numel(axesHandles)>=3);
                if isempty(ax.XLabel.String)
                    xlabel(ax,sprintf('X score t_%d',obj.Components(index)),'FontName',S.FontName,'Interpreter','none');
                end
                if isempty(ax.YLabel.String)
                    ylabel(ax,sprintf('Y score u_%d',obj.Components(index)),'FontName',S.FontName,'Interpreter','none');
                end
                if isempty(ax.Title.String)
                    title(ax,sprintf('PLS component %d',obj.Components(index)), ...
                        'FontName',S.FontName,'FontWeight','bold','Interpreter','none');
                end
                if ~isempty(findobj(ax,'Type','scatter'))
                    patworks.plotting.internal.enableInteractiveLegend(ax, ...
                        'Location','southoutside','Orientation','horizontal','NumColumns',3);
                end
                if ~isempty(obj.ColorInfo.Values) && ~obj.ColorInfo.IsCategorical
                    patworks.plotting.internal.addColorbar(ax,obj.ColorInfo,obj.ColorbarLabel);
                end
                clear cleanup
            end
            if options.ShareYLim && numel(axesHandles)>=2
                yBounds = arrayfun(@(a) ylim(a), axesHandles, 'UniformOutput', false);
                yAll = vertcat(yBounds{:});
                shared = [min(yAll(:,1)), max(yAll(:,2))];
                if all(isfinite(shared)) && shared(2)>shared(1)
                    for a = reshape(axesHandles,1,[])
                        ylim(a, shared);
                    end
                end
            end
            obj.updateSelectedGraphics();
        end
    end

    methods (Access=private)
        function drawSplit(obj,ax,name,column,marker,color,sizeData)
            split = obj.Splits.(name);
            if isempty(split.XScores) || all(isnan(split.YScores(:,column))), return; end
            style = obj.Colors.(name);
            groups = 1;
            if ~isempty(style.Groups), groups = unique(style.Groups(:)).'; end
            for group=groups
                mask = true(size(split.XScores,1),1);
                label = string(name);
                rgb = color;
                if ~isempty(style.Groups)
                    mask = style.Groups==group;
                    label = label+" - "+obj.ColorInfo.Categories(group);
                end
                if ~isempty(style.RGB), rgb = style.RGB(mask,:); end
                x = split.XScores(mask,column);
                y = split.YScores(mask,column);
                handle = scatter(ax,x,y,sizeData,rgb,marker,'filled', ...
                    'MarkerFaceAlpha',.8,'MarkerEdgeColor',[1 1 1], ...
                    'LineWidth',.45,'DisplayName',label,'Tag',"InnerRelations"+string(name));
                obj.ScatterRecords(end+1)=struct('Handle',handle, ...
                    'Cohort',lower(string(name)),'Rows',find(mask));
                handle.ButtonDownFcn=@(source,event)obj.pointClicked(source,event);
                tips = handle.DataTipTemplate.DataTipRows;
                tips(end+1) = dataTipTextRow('Sample',split.SampleIDs(mask));
                map=obj.SampleMap(obj.SampleMap.Cohort==lower(string(name)),:);
                tips(end+1) = dataTipTextRow('Original row',map.OriginalRow(mask));
                handle.DataTipTemplate.DataTipRows = tips;
                if ~isempty(split.Annotations)
                    text(ax,x,y,split.Annotations(mask),'FontSize',8, ...
                        'VerticalAlignment','bottom','Interpreter','none');
                end
            end
        end

        function pointClicked(obj,source,event)
            record=find(arrayfun(@(entry)isequal(entry.Handle,source),obj.ScatterRecords),1);
            if isempty(record) || ~isgraphics(source),return;end
            mapping=obj.ScatterRecords(record);index=[];
            if isstruct(event) && isfield(event,'DataIndex'),index=event.DataIndex;
            elseif isobject(event) && isprop(event,'DataIndex'),index=event.DataIndex;end
            if isempty(index)
                if isstruct(event) && isfield(event,'IntersectionPoint')
                    point=event.IntersectionPoint;
                elseif isobject(event) && isprop(event,'IntersectionPoint')
                    point=event.IntersectionPoint;
                else
                    point=source.Parent.CurrentPoint(1,1:2);
                end
                if numel(point)<2,return;end
                ax=source.Parent;scale=[diff(ax.XLim),diff(ax.YLim)];scale(scale==0)=1;
                distance=((source.XData(:)-point(1))/scale(1)).^2+ ...
                    ((source.YData(:)-point(2))/scale(2)).^2;
                [~,index]=min(distance);
            end
            if ~isnumeric(index) || ~isscalar(index) || ~isfinite(index) || ...
                    index~=fix(index) || index<1 || index>numel(mapping.Rows),return;end
            row=mapping.Rows(index);
            match=find(obj.SampleMap.Cohort==mapping.Cohort & obj.SampleMap.CohortRow==row,1);
            selected=table2struct(obj.SampleMap(match,:));
            fig=ancestor(source,'figure');extend=string(fig.SelectionType)=="extend";
            if isstruct(event) && isfield(event,'SelectionType'),extend=string(event.SelectionType)=="extend";end
            if extend
                current=obj.Selection;same=[];
                if ~isempty(current)
                    same=find(string({current.Cohort})==selected.Cohort & ...
                        [current.OriginalRow]==selected.OriginalRow,1);
                end
                if isempty(same),current(end+1)=selected;else,current(same)=[];end
                selected=current;
            end
            obj.selectSamples(selected);
        end

        function updateSelectedGraphics(obj)
            delete(obj.SelectedGraphics(isgraphics(obj.SelectedGraphics)));
            obj.SelectedGraphics=gobjects(0);
            palette=patworks.plotting.internal.colorMap('tab10');
            for index=1:numel(obj.ScatterRecords)
                record=obj.ScatterRecords(index);handle=record.Handle;
                if ~isgraphics(handle),continue;end
                selectedRows=zeros(0,1);
                for sample=1:numel(obj.Selection)
                    if obj.Selection(sample).Cohort==record.Cohort
                        selectedRows(end+1,1)=obj.Selection(sample).CohortRow; %#ok<AGROW>
                    end
                end
                mask=ismember(record.Rows,selectedRows);
                if ~any(mask),continue;end
                ax=handle.Parent;held=ishold(ax);hold(ax,'on');
                cleanup=onCleanup(@()restoreHold(ax,held));
                obj.SelectedGraphics(end+1)=scatter(ax,handle.XData(mask),handle.YData(mask), ...
                    110,'MarkerEdgeColor',palette(4,:),'MarkerFaceColor','none', ...
                    'LineWidth',1.8,'HandleVisibility','off','HitTest','off','PickableParts','none', ...
                    'Tag','InnerRelationsSelected');
                clear cleanup
            end
        end
        function extent = xExtent(obj,column)
            values = [];
            names = fieldnames(obj.Splits);
            for index=1:numel(names)
                values = [values;obj.Splits.(names{index}).XScores(:,column)]; %#ok<AGROW>
            end
            extent = [min(values),max(values)];
        end
        function drawStatistics(obj,ax,column)
            names = {'Calibration','Test','Validation'};
            statLines = strings(0,1);
            for index=1:3
                item = obj.Splits.(names{index});
                if isempty(item.XScores), continue; end
                stats = item.Statistics(column);
                if stats.Status=="ok"
                    statLines(end+1) = sprintf('%s: r = %.3f, RMSE = %.3g', ...
                        names{index},stats.Correlation,stats.RMSE); %#ok<AGROW>
                else
                    statLines(end+1) = string(names{index})+": "+stats.Status; %#ok<AGROW>
                end
            end
            patworks.plotting.internal.metricsBox(ax,statLines, ...
                Location="northwest",Tag="InnerRelationsStatistics");
        end
    end
end

function [T,U] = scorePair(T,U,width,allowEmpty)
    if allowEmpty && isempty(T) && isempty(U)
        T = zeros(0,width); U = zeros(0,width); return
    end
    if ~isnumeric(T) || ~isnumeric(U) || ~isreal(T) || ~isreal(U) || ...
            ~ismatrix(T) || ~ismatrix(U) || isempty(T) || ...
            ~isequal(size(T),size(U)) || any(~isfinite(T),'all') || any(isinf(U),'all')
        error('patworks:plotting:InvalidInnerScores','Provide matching numeric score matrices.');
    end
    if ~isempty(width) && size(T,2)~=width || ...
            any(any(isnan(U),1) & ~all(isnan(U),1))
        error('patworks:plotting:InvalidInnerScores', ...
            'Splits must share component columns; undefined response columns must be entirely NaN.');
    end
    T = double(T); U = double(U);
end

function validIndices(value,count)
    if ~isnumeric(value) || ~isreal(value) || ~isvector(value) || ...
            any(~isfinite(value) | value<1 | value~=fix(value) | value>count) || ...
            numel(unique(value))~=numel(value)
        error('patworks:plotting:InvalidComponents','Use distinct available positive component indices.');
    end
end

function item = splitData(T,U,annotations,ids)
    count = size(T,1);
    if isempty(ids), ids = (1:count).'; end
    if numel(ids)~=count || ~isvector(ids) && count>0
        error('patworks:plotting:InvalidInnerScores','SampleIDs must identify every sample.');
    end
    if ~isempty(annotations) && (~isvector(annotations) || numel(annotations)~=count)
        error('patworks:plotting:InvalidInnerScores','Annotations must label every sample.');
    end
    item = struct('XScores',T,'YScores',U,'Annotations',string(annotations(:)), ...
        'SampleIDs',string(ids(:)),'Statistics',[]);
end

function stats = relationStats(T,U,calibration)
    empty = struct('Slope',NaN,'Intercept',NaN,'Correlation',NaN, ...
        'RSquared',NaN,'RMSE',NaN,'NumSamples',size(T,1),'Status',"ok");
    stats = repmat(empty,1,size(T,2));
    for component=1:size(T,2)
        x = T(:,component); y = U(:,component);
        if isempty(x), stats(component).Status = "unavailable"; continue; end
        if all(isnan(y)), stats(component).Status = "undefined-response"; continue; end
        if isempty(calibration)
            if numel(x)<2, stats(component).Status = "insufficient-samples"; continue; end
            dx = x-mean(x); dy = y-mean(y);
            denominator = sum(dx.^2);
            if denominator==0, stats(component).Status = "constant-x"; continue; end
            stats(component).Slope = sum(dx.*dy)/denominator;
            stats(component).Intercept = mean(y)-stats(component).Slope*mean(x);
        else
            stats(component).Slope = calibration(component).Slope;
            stats(component).Intercept = calibration(component).Intercept;
            if ~isfinite(stats(component).Slope)
                stats(component).Status = "undefined-calibration-fit"; continue
            end
        end
        dx = x-mean(x); dy = y-mean(y);
        denominator = sqrt(sum(dx.^2)*sum(dy.^2));
        if denominator>0
            stats(component).Correlation = max(-1,min(1,sum(dx.*dy)/denominator));
        end
        residual = y-(stats(component).Slope*x+stats(component).Intercept);
        stats(component).RMSE = sqrt(mean(residual.^2));
        if sum(dy.^2)>0
            stats(component).RSquared = 1-sum(residual.^2)/sum(dy.^2);
        end
    end
end

function restoreHold(ax,held)
    if isgraphics(ax,'axes') && ~held, hold(ax,'off'); end
end

function map=innerSampleMap(splits,originals)
    names=["Calibration","Test","Validation"];
    map=table(strings(0,1),strings(0,1),zeros(0,1),zeros(0,1),zeros(0,1), ...
        VariableNames={'Cohort','SampleID','OriginalRow','InputRow','CohortRow'});
    for index=1:3
        split=splits.(names(index));count=size(split.XScores,1);rows=originals{index};
        if isempty(rows),rows=(1:count)';end
        if ~isnumeric(rows) || ~isreal(rows) || numel(rows)~=count || ...
                (~isempty(rows) && ~isvector(rows)) || any(~isfinite(rows)) || ...
                any(rows<1 | rows>flintmax | rows~=fix(rows)) || numel(unique(rows))~=count
            error('patworks:plotting:InvalidDiagnosticRows', ...
                'Original rows must be distinct positive integers for each cohort.');
        end
        if any(ismissing(split.SampleIDs) | strlength(split.SampleIDs)==0)
            error('patworks:plotting:InvalidDiagnosticIDs','Sample IDs must be nonempty and nonmissing.');
        end
        local=(1:count)';
        map=[map;table(repmat(lower(names(index)),count,1),split.SampleIDs, ...
            double(rows(:)),local,local,VariableNames=map.Properties.VariableNames)]; %#ok<AGROW>
    end
end

function rows=innerRequestedRows(map,cohort,originalRows)
    name=lower(string(cohort));
    if ~isscalar(name) || ismissing(name)
        error('patworks:plotting:UnknownDiagnosticSample','Use a single cohort name.');
    end
    if name=="train",name="calibration";elseif name=="val",name="validation";end
    if ~ismember(name,["calibration","test","validation"]) || ...
            ~isnumeric(originalRows) || ~isreal(originalRows) || ...
            (~isempty(originalRows) && ~isvector(originalRows)) || ...
            any(~isfinite(originalRows)) || ...
            any(originalRows<1 | originalRows>flintmax | originalRows~=fix(originalRows))
        error('patworks:plotting:UnknownDiagnosticSample','Use a known cohort and original row numbers.');
    end
    rows=zeros(numel(originalRows),1);
    for index=1:numel(originalRows)
        found=find(map.Cohort==name & map.OriginalRow==originalRows(index));
        if numel(found)~=1
            error('patworks:plotting:UnknownDiagnosticSample','The requested cohort row is absent.');
        end
        rows(index)=found;
    end
end

function name=innerSplitName(cohort)
    switch lower(string(cohort))
        case "calibration",name='Calibration';
        case "test",name='Test';
        case "validation",name='Validation';
        otherwise,error('patworks:plotting:UnknownDiagnosticSample','Unknown cohort.');
    end
end
