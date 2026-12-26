classdef RegressionInfluencePlot < patworks.plotting.internal.LinkedDiagnosticsView
    %RegressionInfluencePlot - Linked Cook's distance and residual-leverage views
    %   Lower-level interactive view used by the inspectors; for a standard
    %   figure use patworks.plot.distances(model, d, Statistic="cooks").
    %   OBJ = patworks.plotting.RegressionInfluencePlot(MODEL, XCAL, YCAL)
    %   computes the influence of each calibration sample on a fitted MLR,
    %   PCR or PLS model and OBJ.show() draws Cook's distance by sample and
    %   residual against leverage, with selectors for the component count and
    %   response. Click selects; Shift-click toggles.
    %
    %   Options:
    %       Method           - "conditional" (default; fixed fitted scores) or
    %                          "refit" (refit without each sample; slower)
    %       NJobs            - workers for "refit" (default "auto")
    %       Components       - component counts offered (default all)
    %       InitialComponent - count shown first (default the last count with
    %                          defined values)
    %       Response         - response column (default 1)
    %       Metadata         - passed to the model
    %       SampleMetadata   - per-sample metadata passed to each refit
    %       SampleIDs, OriginalRows - sample names and source rows
    %       Colors           - 3-by-3 RGB (only the calibration row is used)
    %       show also takes Visible, Title and FigSize
    %
    %   Notes:
    %       The 4/N line is a screening rule of thumb, not a statistical
    %       limit. Only calibration samples are scored; none are removed.
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       model = fit(patworks.regression.PLS(NumComponents=4), cal.X, cal.Y);
    %       v = patworks.plotting.RegressionInfluencePlot(model, cal.X, cal.Y, NJobs=1);
    %       v.show(Visible="off");
    %       v.closeFigures();
    %
    %   See also patworks.plot.distances, patworks.diagnostics.regressionInfluence, LatentDiagnosticsPlot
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
            obj.Diagnostics=patworks.diagnostics.regressionInfluence(model,Xcal,Ycal, ...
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
            if panel==1
                if isfinite(obj.Diagnostics.Threshold)
                    palette=patworks.plotting.internal.colorMap('tab10');
                    handles(end+1)=yline(ax,obj.Diagnostics.Threshold,'--', ...
                        '4/N screening heuristic','HandleVisibility','off', ...
                        'HitTest','off','PickableParts','none','Color',palette(4,:), ...
                        'Tag','RegressionInfluenceThreshold');
                end
                patworks.plotting.internal.includeInLimits(ax,handles);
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
