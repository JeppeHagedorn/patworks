classdef LatentDiagnosticsPlot < patworks.plotting.internal.LinkedDiagnosticsView
    %LatentDiagnosticsPlot - Linked T² and Q views with a component-count selector
    %   Lower-level interactive view used by the inspectors; for standard
    %   figures use patworks.plot.outlierMap and patworks.plot.distances.
    %   OBJ = patworks.plotting.LatentDiagnosticsPlot(MODEL, XCAL) computes
    %   T² and Q for every component count of a fitted PCA or PLS-family model
    %   and OBJ.show() draws T² against Q and both against sample number,
    %   with buttons to change the number of components. At count K the first
    %   K components are used together; Q is the residual after K components.
    %   Nothing is refitted.
    %
    %   Options:
    %       XTest, XValidation - further cohorts, scored with the calibration
    %                            limits
    %       Components         - component counts offered (default every count
    %                            with defined values)
    %       InitialComponent   - count shown first (default the last count with
    %                            defined values)
    %       Confidence         - limit level (default 0.95)
    %       QLimitMethod, T2LimitMethod - "percentile" (only value)
    %       Metadata, TestMetadata, ValidationMetadata - passed to the model
    %       SampleIDs, TestSampleIDs, ValidationSampleIDs - sample names
    %                            (may repeat)
    %       OriginalRows, TestOriginalRows, ValidationOriginalRows - source
    %                            rows, used to tell repeated IDs apart
    %       Colors             - 3-by-3 RGB for calibration, test, validation
    %       show also takes Visible, Title and FigSize
    %
    %   Methods:
    %       selectSamples(OBJ, COHORT, ROWS), exportSelected (table or CSV),
    %       setComponent, render (into three axes), closeFigures
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration"); test = d.role("test");
    %       model = fit(patworks.regression.PLS(NumComponents=4), cal.X, cal.Y);
    %       v = patworks.plotting.LatentDiagnosticsPlot(model, cal.X, XTest=test.X, InitialComponent=3);
    %       v.show(Visible="off");
    %       v.closeFigures();
    %
    %   See also patworks.plot.outlierMap, patworks.diagnostics.latentDiagnostics, RegressionInfluencePlot
    methods
        function obj=LatentDiagnosticsPlot(model,Xcal,options)
            arguments
                model
                Xcal {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
                options.XTest=[]
                options.XValidation=[]
                options.Components=[]
                options.InitialComponent=[]
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')}=struct()
                options.TestMetadata (1,1) {mustBeA(options.TestMetadata,'struct')}=struct()
                options.ValidationMetadata (1,1) {mustBeA(options.ValidationMetadata,'struct')}=struct()
                options.Confidence (1,1) {mustBeNumeric,mustBeReal,mustBeFinite}=.95
                options.QLimitMethod {mustBeTextScalar}="percentile"
                options.T2LimitMethod {mustBeTextScalar}="percentile"
                options.SampleIDs=[]
                options.TestSampleIDs=[]
                options.ValidationSampleIDs=[]
                options.OriginalRows=[]
                options.TestOriginalRows=[]
                options.ValidationOriginalRows=[]
                options.Colors=[]
            end
            obj.Diagnostics=patworks.diagnostics.latentDiagnostics(model,Xcal, ...
                XTest=options.XTest,XValidation=options.XValidation, ...
                Components=options.Components,Metadata=options.Metadata, ...
                TestMetadata=options.TestMetadata,ValidationMetadata=options.ValidationMetadata, ...
                Confidence=options.Confidence,QLimitMethod=options.QLimitMethod, ...
                T2LimitMethod=options.T2LimitMethod);
            data=obj.Diagnostics;
            counts=[size(data.Calibration.Q,1),0,0];
            if ~isempty(data.Test), counts(2)=size(data.Test.Q,1); end
            if ~isempty(data.Validation), counts(3)=size(data.Validation.Q,1); end
            obj.initialize(data.Components,data.ValidComponents,options.InitialComponent, ...
                counts,{options.SampleIDs,options.TestSampleIDs,options.ValidationSampleIDs}, ...
                {options.OriginalRows,options.TestOriginalRows,options.ValidationOriginalRows}, ...
                {options.Metadata,options.TestMetadata,options.ValidationMetadata},options.Colors);
            obj.ComponentLabel=string(data.ComponentLabel)+" count";
            obj.WindowTitle="Cumulative Q / T2 diagnostics";
        end
    end
    methods (Access=protected)
        function [x,y]=coordinates(obj,name,panel)
            data=obj.Diagnostics.(name);
            if isempty(data), x=zeros(0,1); y=zeros(0,1); return; end
            column=obj.componentIndex();
            switch panel
                case 1, x=data.T2(:,column); y=data.Q(:,column);
                case 2, x=obj.Cohorts.(name).InputRows; y=data.Q(:,column);
                case 3, x=obj.Cohorts.(name).InputRows; y=data.T2(:,column);
            end
        end

        function labels=axisDescriptions(obj)
            suffix=" after "+obj.Component+" "+string(obj.Diagnostics.ComponentLabel);
            scoreLabel="Hotelling T2";
            if contains(string(obj.Diagnostics.Geometry.T2Definition),'zero-origin')
                scoreLabel="Zero-origin score distance";
            end
            labels=[scoreLabel,"Q residual","Q versus score distance"+suffix; ...
                "Cohort input row","Q residual","Cumulative Q"+suffix; ...
                "Cohort input row",scoreLabel,"Cumulative score distance"+suffix];
        end

        function handles=drawReferences(obj,ax,panel)
            handles=gobjects(0);
            column=obj.componentIndex();
            q=obj.Diagnostics.QLimit(column); t2=obj.Diagnostics.T2Limit(column);
            palette=patworks.plotting.internal.colorMap('tab10');
            thresholdColor=palette(4,:);
            if isfinite(q) && panel<=2
                handles(end+1)=yline(ax,q,'--','Q calibration limit', ...
                    'HandleVisibility','off','HitTest','off','PickableParts','none', ...
                    'Color',thresholdColor,'Tag','LatentDiagnosticsQLimit');
            end
            if isfinite(t2) && panel==1
                handles(end+1)=xline(ax,t2,'--','T2 calibration limit', ...
                    'HandleVisibility','off','HitTest','off','PickableParts','none', ...
                    'Color',thresholdColor,'Tag','LatentDiagnosticsT2Limit');
            elseif isfinite(t2) && panel==3
                handles(end+1)=yline(ax,t2,'--','T2 calibration limit', ...
                    'HandleVisibility','off','HitTest','off','PickableParts','none', ...
                    'Color',thresholdColor,'Tag','LatentDiagnosticsT2Limit');
            end
            patworks.plotting.internal.includeInLimits(ax,handles);
        end

        function values=selectedValues(obj,selection)
            n=height(selection); column=obj.componentIndex();
            Q=zeros(n,1); T2=zeros(n,1);
            for index=1:n
                name=upper(extractBefore(selection.Cohort(index),2))+extractAfter(selection.Cohort(index),1);
                data=obj.Diagnostics.(name); row=selection.CohortRow(index);
                Q(index)=data.Q(row,column); T2(index)=data.T2(row,column);
            end
            QLimit=repmat(obj.Diagnostics.QLimit(column),n,1);
            T2Limit=repmat(obj.Diagnostics.T2Limit(column),n,1);
            ValidComponent=repmat(obj.Diagnostics.ValidComponents(column),n,1);
            values=table(Q,T2,QLimit,T2Limit,ValidComponent);
        end

        function message=emptyMessage(obj)
            message="No defined diagnostic values for this component";
            column=obj.componentIndex();
            if ~obj.Diagnostics.ValidComponents(column) && ...
                    isfield(obj.Diagnostics,'InvalidReasons')
                message="Undefined component: "+string(obj.Diagnostics.InvalidReasons(column));
            end
        end
    end
end
