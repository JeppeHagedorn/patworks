classdef RegressionInfluencePlot < patworks.plotting.internal.LinkedDiagnosticsView
    %RegressionInfluencePlot - Explore calibration Cook-style influence
    %   OBJ = RegressionInfluencePlot(MODEL,XCAL,YCAL) calculates regression
    %   influence diagnostics from a fitted native MLR, PCR or PLS model.
    %   SHOW links Cook's distance by input row to residual versus leverage.
    %   Component and observed response-column selectors retain selection.
    %
    %   OBJ = RegressionInfluencePlot(...,Method="conditional") uses the
    %   fixed fitted design or score basis. Method="refit" requests actual
    %   deleted-case model fits from regressionInfluence. The displayed
    %   definition records that distinction. The 4/N screening line is a
    %   heuristic, not a formal outlier test. Only calibration is scored.
    %   Deleted-case refits use NJobs="auto" by default. SampleMetadata
    %   forwards aligned training metadata to each refit.
    %
    %   SampleIDs may repeat. OriginalRows maps observations to distinct
    %   source rows. selectSamples(OBJ,"calibration",ROWS) disambiguates
    %   repeated IDs. Click selects and Shift-click toggles observations.
    %   exportSelected returns current response values and stable IDs.
    %
    %   RENDER draws into two supplied axes without clearing caller data
    %   or changing their colors, labels or hold states. Colors optionally
    %   supplies three RGB rows matching the linked-view cohort convention;
    %   only the calibration color is used here. No rows are removed.
    %
    %   See also patworks.inspector.regressionInfluence, LatentDiagnosticsPlot
    properties (SetAccess=private)
        Response=1 % Observed response column currently displayed
        NumResponses=0 % Number of observed response columns
    end
    events
        ResponseChanged % Displayed observed response column has changed
    end
    methods
        function obj=RegressionInfluencePlot(model,Xcal,Ycal,options)
            arguments
                model
                Xcal {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
                Ycal {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
                options.Components=[]
                options.InitialComponent=[]
                options.Response (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive}=1
                options.Method {mustBeTextScalar}="conditional"
                options.NJobs {patworks.internal.mustBeParallelJobs}="auto"
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')}=struct()
                options.SampleMetadata (1,1) {mustBeA(options.SampleMetadata,'struct')}=struct()
                options.SampleIDs=[]
                options.OriginalRows=[]
                options.Colors=[]
            end
            obj.Diagnostics=patworks.inspector.regressionInfluence(model,Xcal,Ycal, ...
                Components=options.Components,Metadata=options.Metadata,Method=options.Method, ...
                NJobs=options.NJobs,SampleMetadata=options.SampleMetadata);
            data=obj.Diagnostics;
            obj.NumResponses=size(data.CooksDistance,2);
            if options.Response>obj.NumResponses
                error('patworks:plotting:DiagnosticResponse','Response exceeds the observed Y column count.');
            end
            obj.Response=double(options.Response);
            valid=reshape(any(any(data.Defined,1),2),1,[]);
            ids=options.SampleIDs; rows=options.OriginalRows;
            if isempty(ids) && isfield(options.SampleMetadata,'SampleIDs')
                ids=options.SampleMetadata.SampleIDs;
            end
            if isempty(rows) && isfield(options.SampleMetadata,'OriginalRows')
                rows=options.SampleMetadata.OriginalRows;
            end
            obj.initialize(data.ComponentCounts,valid,options.InitialComponent, ...
                [size(data.CooksDistance,1),0,0],{ids,[],[]}, ...
                {rows,[],[]},{options.Metadata,struct(),struct()},options.Colors);
            obj.PanelCount=2;
            obj.TagPrefix="RegressionInfluence";
            obj.WindowTitle="Calibration regression influence";
            obj.ComponentLabel=string(data.ComponentLabel);
        end

        function setResponse(obj,response)
            %setResponse - Display an observed response column
            %   setResponse(OBJ,Q) retains stable sample selections.
            arguments
                obj
                response (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive}
            end
            if response>obj.NumResponses
                error('patworks:plotting:DiagnosticResponse','Response exceeds the observed Y column count.');
            end
            if response==obj.Response, return; end
            obj.Response=double(response);
            obj.redraw(); obj.updateControls();
            notify(obj,'ResponseChanged');
        end
    end
    methods (Access=protected)
        function [x,y]=coordinates(obj,name,panel)
            if name~="Calibration", x=zeros(0,1); y=zeros(0,1); return; end
            data=obj.Diagnostics; column=obj.componentIndex();
            if panel==1
                x=obj.Cohorts.Calibration.InputRows;
                y=data.CooksDistance(:,obj.Response,column);
            else
                x=data.Leverage(:,column);
                y=data.Residuals(:,obj.Response,column);
            end
        end

        function labels=axisDescriptions(obj)
            suffix=" | "+obj.ComponentLabel+" "+obj.Component+" | Y column "+obj.Response;
            definition="Conditional fixed-design influence";
            if string(obj.Diagnostics.Method)=="refit", definition="Deleted-case refit influence"; end
            labels=["Calibration input row","Cook-style distance",definition+suffix; ...
                "Leverage (fitted design)","Observed minus fitted Y", ...
                "Residual versus leverage"+suffix];
        end

        function handles=drawReferences(obj,ax,panel)
            handles=gobjects(0);
            if panel==1 && isfinite(obj.Diagnostics.Threshold)
                palette=patworks.plotting.internal.colorMap('tab10');
                handles(end+1)=yline(ax,obj.Diagnostics.Threshold,'--', ...
                    '4/N screening heuristic','HandleVisibility','off', ...
                    'HitTest','off','PickableParts','none','Color',palette(4,:), ...
                    'Tag','RegressionInfluenceThreshold');
            elseif panel==2
                handles(end+1)=yline(ax,0,':','HandleVisibility','off', ...
                    'HitTest','off','PickableParts','none','Tag','RegressionInfluenceZeroResidual');
            end
        end

        function values=selectedValues(obj,selection)
            data=obj.Diagnostics; column=obj.componentIndex(); rows=selection.CohortRow;
            respCol=repmat(obj.Response,height(selection),1);
            CooksDistance=data.CooksDistance(rows,obj.Response,column);
            Residual=data.Residuals(rows,obj.Response,column);
            Prediction=data.Predictions(rows,obj.Response,column);
            Leverage=data.Leverage(rows,column);
            Defined=data.Defined(rows,obj.Response,column);
            Threshold=repmat(data.Threshold,height(selection),1);
            Method=repmat(string(data.Method),height(selection),1);
            Definition=repmat(string(data.Definition),height(selection),1);
            ThresholdMethod=repmat(string(data.ThresholdMethod),height(selection),1);
            values=table(respCol,CooksDistance,Residual,Prediction,Leverage,Defined, ...
                Threshold,Method,Definition,ThresholdMethod, ...
                'VariableNames',{'Response','CooksDistance','Residual','Prediction', ...
                'Leverage','Defined','Threshold','Method','Definition','ThresholdMethod'});
        end

        function message=emptyMessage(obj)
            data=obj.Diagnostics; column=obj.componentIndex();
            message="Influence undefined for this component / response";
            if ~data.ResidualDFValid(column)
                message="Cook's distance undefined: no residual degrees of freedom";
            elseif data.PerfectFit(1,obj.Response,column)
                message="Cook's distance undefined: zero residual variance";
            elseif all(data.HighLeverage(:,column))
                message="Cook's distance undefined: unit leverage";
            end
        end

        function makeControls(obj,fig)
            S=patworks.plotting.Style;
            barBg=[0.97 0.98 0.99];
            makeControls@patworks.plotting.internal.LinkedDiagnosticsView(obj,fig);
            obj.Controls(end+1)=uicontrol(fig,'Style','text','Units','normalized', ...
                'Position',[.42 .095 .15 .055],'String','Observed Y column', ...
                'FontName',S.FontName,'FontSize',10,'FontWeight','bold', ...
                'BackgroundColor',barBg,'HorizontalAlignment','left');
            obj.Controls(end+1)=uicontrol(fig,'Style','popupmenu','Units','normalized', ...
                'Position',[.575 .098 .11 .058],'String',cellstr(string(1:obj.NumResponses)), ...
                'FontName',S.FontName,'FontSize',10, ...
                'Value',obj.Response,'Tag','RegressionInfluenceResponseSelector', ...
                'Callback',@(source,~) obj.setResponse(source.Value));
        end

        function updateControls(obj)
            updateControls@patworks.plotting.internal.LinkedDiagnosticsView(obj);
            controls=obj.Controls(isgraphics(obj.Controls));
            selector=findobj(controls,'Tag','RegressionInfluenceResponseSelector');
            set(selector,'Value',obj.Response);
        end
    end
end
