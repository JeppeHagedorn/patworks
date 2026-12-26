classdef InfluenceExplorer < handle
    %InfluenceExplorer - Linked Q/T² map, spectra and contributions for a PCA or PLS model
    %   Lower-level interactive view used by the inspectors; for standard
    %   figures use patworks.plot.outlierMap and patworks.plot.contributions.
    %   OBJ = patworks.plotting.InfluenceExplorer(MODEL, XCAL) takes a fitted
    %   PCA or PLS model (or pipeline) and its calibration spectra; OBJ.show()
    %   draws four linked panels: Q against T², the spectra, and the Q and T²
    %   contributions of the selected samples. Click a point to select it,
    %   Shift-click to add or remove. Nothing is refitted.
    %
    %   Inputs:
    %       MODEL - fitted PCA or PLS-family model or pipeline
    %       XCAL  - calibration spectra (rows = samples)
    %
    %   Options:
    %       XTest, XValidation   - further cohorts drawn with the calibration
    %                              model and limits
    %       Axis, AxisLabel      - axis of the spectra and contribution panels
    %                              (default 1..p, "Input feature coordinate")
    %       Metadata, TestMetadata, ValidationMetadata - passed to the model
    %       SampleIDs, TestSampleIDs, ValidationSampleIDs - sample names
    %       OriginalRows, TestOriginalRows, ValidationOriginalRows - row
    %                              numbers in the source data, for selection
    %       IncludedRows, TestIncludedRows, ValidationIncludedRows - rows of
    %                              each matrix to use (order kept)
    %       ColorBy, TestColorBy, ValidationColorBy, ColorMode,
    %       ColorbarLabel ("Value") - point coloring
    %       ContributionMode     - "squared" (default) or "signed"
    %       Thresholds           - struct with Q, T2 and Convention="native"
    %                              (default none; limits are not inferred)
    %       Convention           - "native" (only supported value)
    %       show also takes Visible, Title and FigSize ([12.4 7.6] inches)
    %
    %   Methods:
    %       selectSamples(OBJ, IDS) or selectSamples(OBJ, COHORT, ROWS), or
    %           selectSamples(OBJ, S) with a struct array (Cohort,
    %           OriginalRow), as linkSelections sends it
    %       getSampleMap(OBJ) - cohort, name and rows of every sample
    %       exportSelected(OBJ) - curves and identities of the selection
    %       setContributionMode, render (into four axes), closeFigures
    %
    %   Notes:
    %       Contributions are on the model inputs: after a PCA prefix they do
    %       not map back to wavelengths.
    %       XAxis= and XAxisLabel= are deprecated aliases of Axis= and
    %       AxisLabel= (warn once per session).
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration"); test = d.role("test");
    %       model = fit(patworks.regression.PLS(NumComponents=3), cal.X, cal.Y);
    %       v = patworks.plotting.InfluenceExplorer(model, cal.X, XTest=test.X, Axis=cal.Axis);
    %       v.show(Visible="off");
    %       v.selectSamples("test", 2);
    %       v.closeFigures();
    %
    %   See also patworks.plot.outlierMap, patworks.plot.contributions, patworks.diagnostics.modelContributions, linkSelections
    properties (SetAccess=private)
        Convention="native" % Explicit diagnostic convention
        ContributionMode="squared" % Signed amplitudes or their squares
        Thresholds=[] % Explicit supplied limits with convention
        Selection=struct('Cohort',{},'SampleID',{},'OriginalRow',{}, ...
            'InputRow',{},'CohortRow',{}) % Ordered selected identities
        Figure=gobjects(0) % Current figure, created or supplied
        Axes=gobjects(0) % Current four linked axes
    end
    properties (Access=private)
        Cohorts=struct()
        AxisLabel="Input feature coordinate"
        ColorbarLabel="Value"
        ColorInfo=[]
        Graphics=gobjects(0)
        SelectedGraphics=gobjects(0)
        OwnedFigures=gobjects(0)
        AutomaticYLabels=strings(1,4)
    end
    events
        SelectionChanged % Selection and exported curves have changed
    end
    methods
        function obj=InfluenceExplorer(model,Xcal,options)
            arguments
                model
                Xcal {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
                options.XTest=[]
                options.XValidation=[]
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')}=struct()
                options.TestMetadata (1,1) {mustBeA(options.TestMetadata,'struct')}=struct()
                options.ValidationMetadata (1,1) {mustBeA(options.ValidationMetadata,'struct')}=struct()
                options.Axis=[]
                options.XAxis   % deprecated alias of Axis
                options.AxisLabel {mustBeTextScalar}="Input feature coordinate"
                options.XAxisLabel {mustBeTextScalar}   % deprecated alias of AxisLabel
                options.SampleIDs=[]
                options.TestSampleIDs=[]
                options.ValidationSampleIDs=[]
                options.OriginalRows=[]
                options.TestOriginalRows=[]
                options.ValidationOriginalRows=[]
                options.IncludedRows=[]
                options.TestIncludedRows=[]
                options.ValidationIncludedRows=[]
                options.Convention {mustBeTextScalar,mustBeMember(options.Convention,["native","vendor"])}="native"
                options.ContributionMode {mustBeTextScalar,mustBeMember(options.ContributionMode,["signed","squared"])}="squared"
                options.Thresholds=[]
                options.ColorBy=[]
                options.TestColorBy=[]
                options.ValidationColorBy=[]
                options.ColorMode=[]
                options.ColorbarLabel {mustBeTextScalar}="Value"
            end
            options = patworks.internal.deprecatedOption(options, "XAxis", "Axis", "patworks.plotting.InfluenceExplorer", []);
            options = patworks.internal.deprecatedOption(options, "XAxisLabel", "AxisLabel", "patworks.plotting.InfluenceExplorer", "Input feature coordinate");
            if options.Convention~="native"
                error('patworks:plotting:NativeOnly', ...
                    'External contribution conventions are retired. Use Convention="native".');
            end
            obj.Convention=string(options.Convention);
            obj.ContributionMode=string(options.ContributionMode);
            obj.Thresholds=validatedThresholds(options.Thresholds,obj.Convention);
            obj.AxisLabel=string(options.AxisLabel);
            obj.ColorbarLabel=string(options.ColorbarLabel);
            [estimator,prefix]=patworks.outliers.internal.extractModel(model);
            Xcal=patworks.internal.matrix(Xcal);
            names=["Calibration","Test","Validation"];
            matrices={Xcal,options.XTest,options.XValidation};
            metadata={options.Metadata,options.TestMetadata,options.ValidationMetadata};
            ids={options.SampleIDs,options.TestSampleIDs,options.ValidationSampleIDs};
            originals={options.OriginalRows,options.TestOriginalRows,options.ValidationOriginalRows};
            included={options.IncludedRows,options.TestIncludedRows,options.ValidationIncludedRows};
            colors={options.ColorBy,options.TestColorBy,options.ValidationColorBy};
            pooled=[];
            for index=1:3
                if isempty(matrices{index})
                    if ~isempty(ids{index}) || ~isempty(originals{index}) || ...
                            ~isempty(included{index}) || ~isempty(colors{index})
                        error('patworks:plotting:InfluenceCohort', ...
                            'An absent external cohort cannot have sample mappings or colors.');
                    end
                    obj.Cohorts.(names(index))=[];
                    continue
                end
                X=patworks.internal.matrix(matrices{index});
                if size(X,2)~=size(Xcal,2)
                    error('patworks:estimator:FeatureMismatch','All cohorts need the same input feature width.');
                end
                cohort=makeCohort(estimator,prefix,X,lower(names(index)), ...
                    metadata{index},options.Axis,ids{index},originals{index}, ...
                    included{index},colors{index},obj.Convention,obj.AxisLabel);
                if index>1
                    calibration=obj.Cohorts.Calibration;
                    if ~isequal(cohort.RawXAxis,calibration.RawXAxis) || ...
                            ~isequal(cohort.ModelInputXAxis,calibration.ModelInputXAxis) || ...
                            size(cohort.ModelInputSpectra,2)~=size(calibration.ModelInputSpectra,2)
                        error('patworks:plotting:InfluenceAxis', ...
                            'Cohorts must share input and final model-input coordinates.');
                    end
                end
                if ~isempty(cohort.ColorValues)
                    pooled=[pooled;cohort.ColorValues(:)]; %#ok<AGROW>
                end
                obj.Cohorts.(names(index))=cohort;
            end
            obj.ColorInfo=patworks.plotting.internal.coloring( ...
                pooled,numel(pooled),options.ColorMode,[]);
            if ~isempty(pooled)
                if obj.ColorInfo.IsCategorical
                    palette=patworks.plotting.internal.colorMap('tab10');
                    obj.ColorInfo.Colors=palette(mod(obj.ColorInfo.Groups-1,size(palette,1))+1,:);
                else
                    obj.ColorInfo=patworks.plotting.internal.coloring( ...
                        pooled,numel(pooled),'continuous','viridis');
                end
            end
            palette=patworks.plotting.internal.colorMap('tab10');
            first=0;
            for index=1:3
                cohort=obj.Cohorts.(names(index));
                if isempty(cohort), continue; end
                n=size(cohort.RawSpectra,1);
                cohort.Colors=repmat(palette(index,:),n,1);
                if ~isempty(cohort.ColorValues)
                    cohort.Colors=obj.ColorInfo.Colors(first+(1:n),:);
                    first=first+n;
                end
                obj.Cohorts.(names(index))=cohort;
            end
        end

        function data=getData(obj)
            %getData - Return retained cohort data and current identities
            %   DATA = getData(OBJ) includes both amplitude conventions.
            data=struct('Convention',obj.Convention, ...
                'ContributionMode',obj.ContributionMode,'Thresholds',obj.Thresholds, ...
                'Cohorts',obj.Cohorts,'Selection',obj.Selection);
        end

        function map=getSampleMap(obj)
            %getSampleMap - Return all cohort and source-row identities
            %   MAP = getSampleMap(OBJ) has one row per included sample:
            %   Cohort, SampleID, OriginalRow, InputRow and CohortRow.
            names=["Calibration","Test","Validation"];
            cohort=strings(0,1); ids=strings(0,1); rows=zeros(0,1);
            providedRows=zeros(0,1); cohortRows=zeros(0,1);
            for name=names
                item=obj.Cohorts.(name);
                if isempty(item), continue; end
                n=numel(item.OriginalRows);
                cohort=[cohort;repmat(lower(name),n,1)]; %#ok<AGROW>
                ids=[ids;item.SampleIDs]; %#ok<AGROW>
                rows=[rows;item.OriginalRows]; %#ok<AGROW>
                providedRows=[providedRows;item.InputRows]; %#ok<AGROW>
                cohortRows=[cohortRows;(1:n).']; %#ok<AGROW>
            end
            map=table(cohort,ids,rows,providedRows,cohortRows,'VariableNames', ...
                {'Cohort','SampleID','OriginalRow','InputRow','CohortRow'});
        end

        function selected=selectSamples(obj,identities,originalRows)
            %selectSamples - Select stable IDs or cohort source-row numbers
            %   DATA = selectSamples(OBJ,IDS) replaces the selection.
            %   DATA = selectSamples(OBJ,COHORT,ROWS) disambiguates cohorts.
            %   DATA = selectSamples(OBJ,S) takes a struct array with Cohort
            %   and OriginalRow, for samples of several cohorts at once.
            %   Empty IDs or an empty struct clear the selection.
            %   Duplicate requests retain their first appearance.
            arguments
                obj
                identities
                originalRows=[]
            end
            requested=emptySelection();
            names=["Calibration","Test","Validation"];
            if nargin>=3
                name=cohortName(identities);
                cohort=obj.Cohorts.(name);
                rows=sourceRows(originalRows,[],false);
                if isempty(cohort) && ~isempty(rows)
                    error('patworks:plotting:UnknownInfluenceSample','The requested cohort is absent.');
                end
                for row=reshape(rows,1,[])
                    position=find(cohort.OriginalRows==row,1);
                    if isempty(position)
                        error('patworks:plotting:UnknownInfluenceSample', ...
                            'The source row is unknown or excluded from this cohort.');
                    end
                    requested(end+1)=selectionEntry(name,cohort,position); %#ok<AGROW>
                end
            elseif isstruct(identities)
                if ~isempty(identities) && ~all(isfield(identities,{'Cohort','OriginalRow'}))
                    error('patworks:plotting:DiagnosticSelection', ...
                        'Selection structs require Cohort and OriginalRow.');
                end
                for index=1:numel(identities)
                    name=cohortName(identities(index).Cohort);
                    row=sourceRows(identities(index).OriginalRow,1,false);
                    cohort=obj.Cohorts.(name);
                    position=[];
                    if ~isempty(cohort), position=find(cohort.OriginalRows==row,1); end
                    if isempty(position)
                        error('patworks:plotting:UnknownInfluenceSample', ...
                            'The source row is unknown or excluded from this cohort.');
                    end
                    requested(end+1)=selectionEntry(name,cohort,position); %#ok<AGROW>
                end
            elseif ~isempty(identities)
                wanted=sampleIDs(identities,[],"selection");
                for id=reshape(wanted,1,[])
                    matches=emptySelection();
                    for name=names
                        cohort=obj.Cohorts.(name);
                        if isempty(cohort), continue; end
                        position=find(cohort.SampleIDs==id);
                        if ~isempty(position)
                            matches(end+1)=selectionEntry(name,cohort,position); %#ok<AGROW>
                        end
                    end
                    if isempty(matches)
                        error('patworks:plotting:UnknownInfluenceSample','A sample ID is unknown or excluded.');
                    elseif numel(matches)>1
                        error('patworks:plotting:AmbiguousInfluenceSample', ...
                            'This ID occurs in multiple cohorts; select by cohort and original row.');
                    end
                    requested(end+1)=matches; %#ok<AGROW>
                end
            end
            obj.applySelection(uniqueSelection(requested));
            selected=obj.exportSelected();
        end

        function selected=exportSelected(obj)
            %exportSelected - Export selected numeric curves and same figure
            %   DATA = exportSelected(OBJ) includes source/input row maps,
            %   raw and model-input coordinates and all signed/squared data.
            calibration=obj.Cohorts.Calibration;
            n=numel(obj.Selection);
            p=size(calibration.RawSpectra,2);
            k=size(calibration.ModelInputSpectra,2);
            selected=struct('Cohort',strings(n,1),'SampleIDs',strings(n,1), ...
                'OriginalRows',zeros(n,1),'InputRows',zeros(n,1), ...
                'RawSpectra',zeros(n,p),'ModelInputSpectra',zeros(n,k), ...
                'QAmplitude',zeros(n,k),'T2Amplitude',zeros(n,k), ...
                'QContributions',zeros(n,k),'T2Contributions',zeros(n,k), ...
                'QResiduals',zeros(n,1),'HotellingT2',zeros(n,1), ...
                'RawXAxis',calibration.RawXAxis,'ModelInputXAxis',calibration.ModelInputXAxis, ...
                'ContributionXAxisLabel',calibration.ContributionXAxisLabel, ...
                'Convention',obj.Convention,'ContributionMode',obj.ContributionMode, ...
                'Units',calibration.Units,'Thresholds',obj.Thresholds,'Figure',obj.Figure);
            numericFields=["RawSpectra","ModelInputSpectra","QAmplitude","T2Amplitude", ...
                "QContributions","T2Contributions","QResiduals","HotellingT2"];
            for index=1:n
                entry=obj.Selection(index);
                cohort=obj.Cohorts.(cohortName(entry.Cohort));
                selected.Cohort(index)=entry.Cohort;
                selected.SampleIDs(index)=entry.SampleID;
                selected.OriginalRows(index)=entry.OriginalRow;
                selected.InputRows(index)=entry.InputRow;
                for field=numericFields
                    selected.(field)(index,:)=cohort.(field)(entry.CohortRow,:);
                end
            end
        end

        function setContributionMode(obj,mode)
            %setContributionMode - Switch signed amplitudes or their squares
            %   setContributionMode(OBJ,"signed") retains overview distances.
            arguments
                obj
                mode {mustBeTextScalar,mustBeMember(mode,["signed","squared"])}
            end
            obj.ContributionMode=string(mode);
            obj.updateSelectionGraphics();
        end

        function [fig,ax]=show(obj,options)
            %show - Create four linked diagnostic and spectral axes
            %   [FIG,AX] = SHOW(OBJ,Visible="off") permits headless exports.
            arguments
                obj
                options.Visible {patworks.internal.mustBeOnOff} = "on"
                options.Title {mustBeTextScalar}="PCA/PLS influence explorer"
                options.FigSize {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive}=[12.4 7.6]
            end
            options.Visible = patworks.internal.onOff(options.Visible);
            if ~isvector(options.FigSize) || numel(options.FigSize)~=2
                error('patworks:plotting:InvalidFigureSize','FigSize must contain width and height.');
            end
            S=patworks.plotting.Style;
            fig=figure('DefaultAxesColorOrder',patworks.plotting.internal.colorMap('tab10'), ...
                'Colormap',patworks.plotting.internal.colorMap('viridis'), ...
                'Visible',options.Visible,'Color','white','Units','inches', ...
                'Position',[.8 .8 reshape(options.FigSize,1,2)], ...
                'Name',options.Title,'NumberTitle','off');
            patworks.plotting.internal.lightFigure(fig);
            obj.OwnedFigures(end+1)=fig;
            plotPanel=uipanel(fig,'Units','normalized','Position',[0 .09 1 .91], ...
                'BorderType','none','BackgroundColor','white');
            layout=tiledlayout(plotPanel,2,2,'TileSpacing','compact','Padding','compact');
            ax=gobjects(1,4);
            for index=1:4, ax(index)=nexttile(layout); end
            obj.render(ax);
            title(layout,options.Title,'FontName',S.FontName,'FontSize',S.TitleFontSize, ...
                'FontWeight','bold','Interpreter','none');
            barBg=[0.97 0.98 0.99];
            uipanel(fig,'Units','normalized','Position',[0 0 1 .09], ...
                'BorderType','line','HighlightColor',[0.84 0.87 0.90],'BackgroundColor',barBg);
            uicontrol(fig,'Style','text','Units','normalized','Position',[.02 .02 .14 .05], ...
                'String','Contribution mode:','FontName',S.FontName,'FontSize',10,'FontWeight','bold', ...
                'BackgroundColor',barBg,'HorizontalAlignment','left');
            modeVal=1+double(obj.ContributionMode=="signed");
            uicontrol(fig,'Style','popupmenu','Units','normalized','Position',[.165 .022 .12 .052], ...
                'String',{'squared','signed'},'Value',modeVal,'FontName',S.FontName,'FontSize',10, ...
                'Tag','InfluenceModeSelector', ...
                'Callback',@(src,~) obj.setContributionMode(src.String{src.Value}));
            uicontrol(fig,'Style','pushbutton','Units','normalized','Position',[.30 .022 .11 .052], ...
                'String','Clear selection','FontName',S.FontName,'FontSize',10, ...
                'Tag','InfluenceClearSelection','Callback',@(~,~) obj.selectSamples([]));
            uicontrol(fig,'Style','text','Units','normalized','Position',[.43 .02 .55 .05], ...
                'String','Click points in Q vs T² to inspect raw spectra & variable contributions (Shift-click toggles).', ...
                'FontName',S.FontName,'FontSize',9.5,'ForegroundColor',[0.25 0.30 0.36], ...
                'BackgroundColor',barBg,'HorizontalAlignment','left');
        end

        function [fig,ax]=render(obj,ax)
            %render - Compose into four axes without clearing caller data
            %   [FIG,AX] = render(OBJ,AX) retains labels and hold states.
            arguments
                obj
                ax
            end
            if ~isvector(ax) || numel(ax)~=4 || ~all(isgraphics(ax,'axes')) || numel(unique(ax))~=4
                error('patworks:plotting:InvalidAxes','Provide four distinct axes in one figure.');
            end
            fig=ancestor(ax(1),'figure');
            if any(arrayfun(@(value) ancestor(value,'figure')~=fig,ax))
                error('patworks:plotting:InvalidAxes','All four axes must share a figure.');
            end
            oldAxes=obj.Axes;
            oldLabels=obj.AutomaticYLabels;
            automaticLabels=strings(1,4);
            if numel(oldAxes)==4 && all(isgraphics(oldAxes,'axes'))
                for index=1:4
                    previous=find(oldAxes==ax(index),1);
                    if ~isempty(previous) && isequal( ...
                            string(ax(index).YLabel.String),oldLabels(previous))
                        automaticLabels(index)=oldLabels(previous);
                    end
                end
            end
            deleteValid(obj.SelectedGraphics); obj.SelectedGraphics=gobjects(0);
            deleteValid(obj.Graphics); obj.Graphics=gobjects(0);
            obj.Figure=fig; obj.Axes=ax;
            obj.AutomaticYLabels=automaticLabels;
            names=["Calibration","Test","Validation"];
            markers={'o','s','^'};
            previous=ax(1).NextPlot;
            cleanup=onCleanup(@() restoreNextPlot(ax(1),previous));
            hold(ax(1),'on');
            finiteCount=0;
            for index=1:3
                cohort=obj.Cohorts.(names(index));
                if isempty(cohort), continue; end
                valid=isfinite(cohort.QResiduals) & isfinite(cohort.HotellingT2);
                if ~any(valid), continue; end
                finiteCount=finiteCount+nnz(valid);
                points=scatter(ax(1),cohort.QResiduals(valid),cohort.HotellingT2(valid), ...
                    34,cohort.Colors(valid,:),markers{index},'filled', ...
                    'MarkerEdgeColor','white','LineWidth',.5, ...
                    'DisplayName',names(index),'Tag',"Influence"+names(index));
                points.UserData=struct('Cohort',lower(names(index)), ...
                    'CohortRows',find(valid),'OriginalRows',cohort.OriginalRows(valid), ...
                    'SampleIDs',cohort.SampleIDs(valid));
                points.ButtonDownFcn=@(source,event) obj.clicked(source,event);
                tips=points.DataTipTemplate.DataTipRows;
                tips(end+1)=dataTipTextRow('Sample',cohort.SampleIDs(valid));
                tips(end+1)=dataTipTextRow('Original row',cohort.OriginalRows(valid));
                if ~isempty(cohort.ColorValues)
                    tips(end+1)=dataTipTextRow(obj.ColorbarLabel,cohort.ColorValues(valid));
                end
                points.DataTipTemplate.DataTipRows=tips;
                obj.Graphics(end+1)=points;
            end
            if finiteCount==0
                obj.Graphics(end+1)=text(ax(1),.5,.5, ...
                    'No finite paired Q/T2 coordinates in included rows', ...
                    'Units','normalized','HorizontalAlignment','center', ...
                    'Interpreter','none','Tag','InfluenceUndefinedOverview');
            end
            if obj.ColorInfo.IsCategorical && ~isempty(obj.ColorInfo.Values)
                palette=patworks.plotting.internal.colorMap('tab10');
                for index=1:numel(obj.ColorInfo.Categories)
                    rgb=palette(mod(index-1,size(palette,1))+1,:);
                    obj.Graphics(end+1)=plot(ax(1),NaN,NaN,'o', ...
                        'Color',rgb,'MarkerFaceColor',rgb,'LineStyle','none', ...
                        'DisplayName',obj.ColorInfo.Categories(index), ...
                        'HitTest','off','PickableParts','none','Tag','InfluenceColorCategory');
                end
            end
            limits=gobjects(0,1);
            if ~isempty(obj.Thresholds)
                threshColor=patworks.plotting.internal.colorRgb(patworks.plotting.Style.ThresholdColor);
                limits(1,1)=xline(ax(1),obj.Thresholds.Q,'--', ...
                    'Color',threshColor,'LineWidth',1.4, ...
                    'Tag','InfluenceQThreshold','HandleVisibility','off');
                limits(2,1)=yline(ax(1),obj.Thresholds.T2,'--', ...
                    'Color',threshColor,'LineWidth',1.4, ...
                    'Tag','InfluenceT2Threshold','HandleVisibility','off');
                obj.Graphics=[obj.Graphics,reshape(limits,1,[])];
            end
            if isempty(ax(1).Legend) && finiteCount>0
                obj.Graphics(end+1)=patworks.plotting.internal.enableInteractiveLegend( ...
                    ax(1),'Location','best');
            end
            if ~isempty(obj.ColorInfo.Values) && ~obj.ColorInfo.IsCategorical
                previousBars=findall(fig,'Type','colorbar');
                scale=patworks.plotting.internal.addColorbar( ...
                    ax(1),obj.ColorInfo,obj.ColorbarLabel);
                if ~any(scale==previousBars)
                    obj.Graphics(end+1)=scale;
                end
            end
            clear cleanup
            S=patworks.plotting.Style;
            calibration=obj.Cohorts.Calibration;
            xlabels=["Q residual ("+obj.Convention+")",obj.AxisLabel, ...
                calibration.ContributionXAxisLabel,calibration.ContributionXAxisLabel];
            ylabels=["Hotelling T² ("+obj.Convention+")","Input intensity",obj.contributionLabels()];
            titles=["Diagnostic distance","Selected input spectra", ...
                "Selected Q contributions","Selected T² contributions"];
            modes=["scatter","spectral","spectral","spectral"];
            for index=1:4
                patworks.plotting.internal.styleAxes(ax(index),Mode=modes(index),Compact=true);
                if isempty(ax(index).XLabel.String)
                    xlabel(ax(index),xlabels(index),'FontName',S.FontName,'Interpreter','none');
                end
                if isempty(ax(index).YLabel.String)
                    ylabel(ax(index),ylabels(index),'FontName',S.FontName,'Interpreter','none');
                    obj.AutomaticYLabels(index)=ylabels(index);
                end
                if isempty(ax(index).Title.String)
                    title(ax(index),titles(index),'FontName',S.FontName,'FontWeight','bold','Interpreter','none');
                end
            end
            patworks.plotting.internal.includeInLimits(ax(1),limits);
            obj.updateSelectionGraphics();
        end

        function closeFigures(obj)
            %closeFigures - Close only figures created by this viewer
            %   Caller-supplied figures remain open.
            figures=obj.OwnedFigures(isgraphics(obj.OwnedFigures,'figure'));
            close(figures);
            obj.OwnedFigures=gobjects(0);
        end

        function delete(obj)
            %delete - Remove owned graphics and close owned figures
            deleteValid(obj.SelectedGraphics);
            deleteValid(obj.Graphics);
            % A figure callback can release the last reference to this
            % viewer during CLOSE. Delete owned figures without calling
            % their close request again.
            figures=obj.OwnedFigures;
            obj.OwnedFigures=gobjects(0);
            deleteValid(figures);
        end
    end
    methods (Access=private)
        function applySelection(obj,selection)
            obj.Selection=selection;
            obj.updateSelectionGraphics();
            notify(obj,'SelectionChanged');
        end
        function clicked(obj,source,event)
            if ~isgraphics(source), return; end
            mapping=source.UserData;
            if isempty(mapping.CohortRows), return; end
            if (isstruct(event) && isfield(event,'DataIndex')) || ...
                    (isobject(event) && isprop(event,'DataIndex'))
                index=event.DataIndex;
            else
                if (isstruct(event) && isfield(event,'IntersectionPoint')) || ...
                        (isobject(event) && isprop(event,'IntersectionPoint'))
                    coordinate=event.IntersectionPoint;
                else
                    coordinate=source.Parent.CurrentPoint(1,:);
                end
                scale=[diff(source.Parent.XLim),diff(source.Parent.YLim)];
                scale(scale<=0)=1;
                distance=((source.XData(:)-coordinate(1))/scale(1)).^2+ ...
                    ((source.YData(:)-coordinate(2))/scale(2)).^2;
                [~,index]=min(distance);
            end
            if ~isnumeric(index) || ~isscalar(index) || ~isfinite(index) || ...
                    index<1 || fix(index)~=index || index>numel(mapping.CohortRows)
                return
            end
            cohort=obj.Cohorts.(cohortName(mapping.Cohort));
            entry=selectionEntry(cohortName(mapping.Cohort),cohort,mapping.CohortRows(index));
            extend=isgraphics(obj.Figure,'figure') && string(obj.Figure.SelectionType)=="extend";
            if isstruct(event) && isfield(event,'SelectionType')
                extend=string(event.SelectionType)=="extend";
            end
            selected=entry;
            if extend
                selected=obj.Selection;
                same=[];
                if ~isempty(selected)
                    same=find([selected.Cohort]==entry.Cohort & ...
                        [selected.OriginalRow]==entry.OriginalRow,1);
                end
                if isempty(same), selected(end+1)=entry; else, selected(same)=[]; end
            end
            obj.applySelection(selected);
        end
        function labels=contributionLabels(obj)
            if obj.ContributionMode=="signed"
                labels=["Signed Q amplitude","Signed T2 amplitude"];
            else
                labels=["Squared Q amplitude","Squared T2 amplitude"];
            end
        end
        function updateSelectionGraphics(obj)
            deleteValid(obj.SelectedGraphics); obj.SelectedGraphics=gobjects(0);
            if numel(obj.Axes)~=4 || ~all(isgraphics(obj.Axes,'axes')), return; end
            labels=obj.contributionLabels();
            for index=3:4
                old=obj.AutomaticYLabels(index);
                if strlength(old)>0 && string(obj.Axes(index).YLabel.String)==old
                    ylabel(obj.Axes(index),labels(index-2),'Interpreter','none');
                    obj.AutomaticYLabels(index)=labels(index-2);
                end
            end
            for index=1:numel(obj.Selection)
                entry=obj.Selection(index);
                cohort=obj.Cohorts.(cohortName(entry.Cohort));
                row=entry.CohortRow;
                rgb=cohort.Colors(row,:);
                label=entry.Cohort+": "+entry.SampleID;
                q=cohort.QContributions(row,:); t2=cohort.T2Contributions(row,:);
                if obj.ContributionMode=="signed"
                    q=cohort.QAmplitude(row,:); t2=cohort.T2Amplitude(row,:);
                end
                for panel=1:4
                    ax=obj.Axes(panel);
                    previous=ax.NextPlot;
                    cleanup=onCleanup(@() restoreNextPlot(ax,previous));
                    hold(ax,'on');
                    if panel==1
                        h=scatter(ax,cohort.QResiduals(row),cohort.HotellingT2(row), ...
                            100,'o','MarkerEdgeColor',rgb,'LineWidth',1.8, ...
                            'HandleVisibility','off','Tag','InfluenceSelectedPoint', ...
                            'HitTest','off','PickableParts','none');
                    elseif panel==2
                        h=plot(ax,cohort.RawXAxis,cohort.RawSpectra(row,:), ...
                            'Color',rgb,'LineWidth',1.2,'DisplayName',label, ...
                            'Tag','InfluenceSelectedSpectrum');
                    elseif panel==3
                        h=plot(ax,cohort.ModelInputXAxis,q,'Color',rgb, ...
                            'LineWidth',1.2,'DisplayName',label,'Tag','InfluenceSelectedQ');
                    else
                        h=plot(ax,cohort.ModelInputXAxis,t2,'Color',rgb, ...
                            'LineWidth',1.2,'DisplayName',label,'Tag','InfluenceSelectedT2');
                    end
                    obj.SelectedGraphics(end+1)=h;
                    clear cleanup
                end
            end
            if ~isempty(obj.Selection) && isempty(obj.Axes(2).Legend)
                handles=findobj(obj.Axes(2),'Tag','InfluenceSelectedSpectrum');
                obj.SelectedGraphics(end+1)=legend(obj.Axes(2),flipud(handles), ...
                    'Location','best','Interpreter','none');
            end
        end
    end
end

function cohort=makeCohort(estimator,prefix,X,name,metadata,axis,ids,originals,included,colors,convention,axisLabel)
    n=size(X,1);
    originals=sourceRows(originals,n,true);
    ids=sampleIDs(ids,n,name+":"+compose("%.17g",originals));
    selected=inputRows(included,n);
    excluded=setdiff((1:n).',selected,'stable');
    colorValues=[];
    if ~isempty(colors)
        if ~isvector(colors) || numel(colors)~=n
            error('patworks:plotting:InvalidColors','Color values must match all provided cohort rows.');
        end
        colorValues=colors(selected);
        colorValues=colorValues(:);
    end
    rawAxis=axis;
    if isempty(rawAxis) && isfield(metadata,'XAxis'), rawAxis=metadata.XAxis; end
    if isempty(rawAxis), rawAxis=1:size(X,2); end
    if ~isnumeric(rawAxis) || ~isreal(rawAxis) || ~isvector(rawAxis) || ...
            numel(rawAxis)~=size(X,2) || any(~isfinite(rawAxis),'all')
        error('patworks:plotting:InfluenceAxis','Supply one finite numeric input coordinate per variable.');
    end
    rawAxis=reshape(double(rawAxis),1,[]);
    if ~isempty(axis), metadata.XAxis=rawAxis; end
    work=selected;
    if isempty(work), work=1; end
    processed=X(work,:);
    for index=1:numel(prefix)
        processed=prefix{index}.transform(processed,Metadata=metadata);
        metadata=prefix{index}.transformMetadata(metadata);
        if size(processed,1)~=numel(work)
            error('patworks:plotting:InfluenceRows','Preprocessing must preserve sample rows.');
        end
    end
    contributions=patworks.diagnostics.modelContributions( ...
        estimator,processed,Metadata=metadata,Convention=convention);
    kept=(1:numel(selected)).';
    contributionLabel="Model-input component / feature index";
    if isfield(metadata,'XAxis') && ~isempty(metadata.XAxis)
        contributionLabel="Model-input "+axisLabel;
    end
    cohort=struct('Name',name,'SampleIDs',ids(selected), ...
        'OriginalRows',originals(selected),'InputRows',selected, ...
        'ExcludedOriginalRows',originals(excluded),'ExcludedSampleIDs',ids(excluded), ...
        'RawSpectra',X(selected,:),'ModelInputSpectra',processed(kept,:), ...
        'RawXAxis',rawAxis,'ModelInputXAxis',contributions.XAxis, ...
        'ContributionXAxisLabel',contributionLabel, ...
        'QAmplitude',contributions.QAmplitude(kept,:), ...
        'T2Amplitude',contributions.T2Amplitude(kept,:), ...
        'QContributions',contributions.QContributions(kept,:), ...
        'T2Contributions',contributions.T2Contributions(kept,:), ...
        'QResiduals',contributions.QResiduals(kept,:), ...
        'HotellingT2',contributions.HotellingT2(kept,:), ...
        'DefinedT2',contributions.DefinedT2,'ValidComponents',contributions.ValidComponents, ...
        'Units',contributions.Units,'ColorValues',{colorValues},'Colors',zeros(numel(selected),3));
end

function rows=sourceRows(value,n,defaultAll)
    if isempty(value) && defaultAll
        rows=(1:n).';
        return
    end
    if ~isnumeric(value) || ~isreal(value) || (~isempty(value) && ~isvector(value)) || ...
            any(~isfinite(value) | value<1 | value>flintmax | fix(value)~=value,'all') || ...
            (~isempty(n) && numel(value)~=n)
        error('patworks:plotting:InfluenceRows','Source rows must be positive exact integer indices.');
    end
    rows=double(value(:));
    if defaultAll && numel(unique(rows))~=numel(rows)
        error('patworks:plotting:InfluenceRows','Source row mappings must be distinct.');
    end
end

function rows=inputRows(value,n)
    if isempty(value)
        rows=(1:n).';
    elseif islogical(value) && isvector(value) && numel(value)==n
        rows=find(value(:));
    else
        rows=sourceRows(value,[],false);
        if any(rows>n) || numel(unique(rows))~=numel(rows)
            error('patworks:plotting:InfluenceRows','IncludedRows must contain distinct provided row positions.');
        end
    end
end

function ids=sampleIDs(value,n,defaults)
    if isempty(value) && ~isempty(n)
        ids=reshape(string(defaults),[],1);
        return
    end
    if isnumeric(value) || islogical(value)
        if ~isreal(value) || any(~isfinite(value),'all')
            error('patworks:plotting:InfluenceIDs','Numeric IDs must be finite and real.');
        end
        if isfloat(value), ids=compose("%.17g",value(:)); else, ids=string(value(:)); end
    elseif isstring(value) || iscellstr(value) || iscategorical(value) || ischar(value)
        if iscategorical(value) && any(isundefined(value),'all')
            error('patworks:plotting:InfluenceIDs','Categorical IDs must be defined.');
        end
        ids=string(value);
        if ischar(value) && ~isrow(value)
            error('patworks:plotting:InfluenceIDs','Use one string per sample ID.');
        end
    else
        error('patworks:plotting:InfluenceIDs','Use finite numeric or nonmissing text sample IDs.');
    end
    if ~isvector(ids) || (~isempty(n) && numel(ids)~=n) || ...
            any(ismissing(ids) | strlength(ids)==0,'all')
        error('patworks:plotting:InfluenceIDs','IDs must match provided rows and be nonempty.');
    end
    ids=string(ids(:));
    if ~isempty(n) && numel(unique(ids))~=numel(ids)
        error('patworks:plotting:InfluenceIDs','Sample IDs must be unique within a cohort.');
    end
end

function limits=validatedThresholds(limits,convention)
    if isempty(limits), return; end
    valid=isstruct(limits) && isscalar(limits) && ...
        all(isfield(limits,{'Q','T2','Convention'}));
    if valid
        valid=isnumeric(limits.Q) && isreal(limits.Q) && isscalar(limits.Q) && ...
            isfinite(limits.Q) && limits.Q>=0 && isnumeric(limits.T2) && ...
            isreal(limits.T2) && isscalar(limits.T2) && isfinite(limits.T2) && ...
            limits.T2>=0 && (ischar(limits.Convention) || isstring(limits.Convention)) && ...
            isscalar(string(limits.Convention)) && string(limits.Convention)==convention;
    end
    if ~valid
        error('patworks:plotting:InfluenceThresholds', ...
            'Thresholds need finite nonnegative Q/T2 limits and a matching Convention.');
    end
end

function name=cohortName(value)
    names=["Calibration","Test","Validation"];
    if ~(ischar(value) || isstring(value)) || ~isscalar(string(value))
        error('patworks:plotting:InfluenceCohort','Use calibration, test or validation.');
    end
    index=find(strcmpi(string(value),names),1);
    if isempty(index)
        error('patworks:plotting:InfluenceCohort','Use calibration, test or validation.');
    end
    name=names(index);
end

function entry=selectionEntry(name,cohort,row)
    entry=struct('Cohort',lower(string(name)),'SampleID',cohort.SampleIDs(row), ...
        'OriginalRow',cohort.OriginalRows(row),'InputRow',cohort.InputRows(row),'CohortRow',row);
end

function selection=emptySelection()
    selection=struct('Cohort',{},'SampleID',{},'OriginalRow',{},'InputRow',{},'CohortRow',{});
end

function selected=uniqueSelection(selected)
    if isempty(selected), return; end
    keys=[selected.Cohort]+":"+compose("%.17g",[selected.OriginalRow]);
    [~,indices]=unique(keys,'stable');
    selected=selected(indices);
end

function deleteValid(handles)
    delete(handles(isgraphics(handles)));
end

function restoreNextPlot(ax,value)
    if isgraphics(ax,'axes'), ax.NextPlot=value; end
end
