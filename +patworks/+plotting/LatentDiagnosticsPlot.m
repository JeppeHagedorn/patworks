classdef LatentDiagnosticsPlot < patworks.plotting.internal.LinkedDiagnosticsView
    %LatentDiagnosticsPlot - Explore cumulative Q and T2 by component
    %   OBJ = LatentDiagnosticsPlot(MODEL,XCAL) calculates native diagnostic
    %   paths from a fitted PCA or PLS-family model. SHOW creates linked
    %   T2-versus-Q and sample-index panels with component navigation.
    %   Diagnostics use the first K components together at each count K;
    %   Q is the cumulative reconstruction residual, not an individual PC.
    %
    %   OBJ = LatentDiagnosticsPlot(...,XTest=XT,XValidation=XV) adds
    %   held-out cohorts using calibration geometry and limits. Components
    %   chooses counts; InitialComponent defaults to the last valid count.
    %   Metadata, TestMetadata and ValidationMetadata are forwarded to the
    %   diagnostic calculation. No model or preprocessing is refitted.
    %
    %   SampleIDs and OriginalRows identify calibration observations.
    %   Test and Validation prefixes supply their corresponding mappings.
    %   IDs may repeat; selectSamples(OBJ,COHORT,ROWS) disambiguates them.
    %   Click selects and Shift-click toggles. Selection persists when the
    %   component changes. exportSelected returns a table or writes CSV.
    %
    %   RENDER composes into three supplied axes, retaining caller colors,
    %   labels, existing graphics and hold states. Colors is an optional
    %   three-by-three RGB override for calibration, test and validation.
    %   closeFigures closes only figures created by SHOW.
    %
    %   See also patworks.inspector.latentDiagnostics, RegressionInfluencePlot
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
            obj.Diagnostics=patworks.inspector.latentDiagnostics(model,Xcal, ...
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
