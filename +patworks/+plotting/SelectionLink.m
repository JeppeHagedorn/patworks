classdef SelectionLink < handle
    %SelectionLink - Keep the selected samples in step across linked diagnostic views
    %   LINK = patworks.plotting.SelectionLink(VIEWS) links interactive views
    %   (LatentDiagnosticsPlot, RegressionInfluencePlot, InnerRelationsPlot,
    %   InfluenceExplorer, OutlierTriagePlot, DetectionPerformancePlot):
    %   selecting samples in one selects the same cohort and original row in
    %   the others. Lower-level class used by the inspectors; create it with
    %   linkSelections. Keep LINK while you need the link; delete(LINK)
    %   disconnects the views without closing them.
    %
    %   Inputs:
    %       VIEWS - cell of two or more views with Selection, getSampleMap
    %               and selectSamples
    %
    %   Options:
    %       LinkComponents - also keep the component count in step (default
    %                        false)
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       model = fit(patworks.regression.PLS(NumComponents=3), cal.X, cal.Y);
    %       a = patworks.plotting.LatentDiagnosticsPlot(model, cal.X);
    %       b = patworks.plotting.RegressionInfluencePlot(model, cal.X, cal.Y, NJobs=1);
    %       link = patworks.plotting.SelectionLink({a, b});
    %       a.selectSamples("calibration", 3);
    %       numel(b.Selection)
    %       delete(link);
    %
    %   See also linkSelections, LatentDiagnosticsPlot, InnerRelationsPlot
    properties (SetAccess=private)
        Views={}
        LinkComponents=false
    end
    properties (Access=private)
        Listeners=event.listener.empty(0,1)
        Updating=false
    end
    methods
        function obj=SelectionLink(views,options)
            arguments
                views {mustBeA(views,'cell')}
                options.LinkComponents (1,1) {mustBeA(options.LinkComponents,'logical')}=false
            end
            if ~isvector(views) || numel(views)<2
                error('patworks:plotting:SelectionLink','Provide at least two diagnostic views.');
            end
            for index=1:numel(views)
                view=views{index};
                if ~isa(view,'handle') || ~isscalar(view) || ~isvalid(view) || ...
                        ~isprop(view,'Selection') || ~ismethod(view,'getSampleMap') || ...
                        ~ismethod(view,'selectSamples') || ~any(strcmp(events(view),'SelectionChanged'))
                    error('patworks:plotting:SelectionLink','Views must expose the diagnostic selection contract.');
                end
            end
            obj.Views=reshape(views,1,[]);
            obj.LinkComponents=options.LinkComponents;
            for index=1:numel(obj.Views)
                obj.Listeners(end+1)=addlistener(obj.Views{index},'SelectionChanged', ...
                    @(~,~)obj.synchronize(index));
                if obj.LinkComponents && ismethod(obj.Views{index},'setComponent') && ...
                        any(strcmp(events(obj.Views{index}),'ComponentChanged'))
                    obj.Listeners(end+1)=addlistener(obj.Views{index},'ComponentChanged', ...
                        @(~,~)obj.synchronizeComponent(index));
                end
            end
        end
        function delete(obj)
            %DELETE - Disconnect selection listeners without closing views
            %   DELETE(LINK) leaves all figures and selections intact.
            %
            %   See also linkSelections
            delete(obj.Listeners(isvalid(obj.Listeners)));
            obj.Listeners=event.listener.empty(0,1);
        end
    end
    methods (Access=private)
        function synchronize(obj,sourceIndex)
            if obj.Updating || ~isvalid(obj.Views{sourceIndex}),return;end
            obj.Updating=true;cleanup=onCleanup(@()obj.releaseGuard()); %#ok<NASGU>
            selection=obj.Views{sourceIndex}.Selection;
            for index=1:numel(obj.Views)
                if index==sourceIndex || ~isvalid(obj.Views{index}),continue;end
                map=obj.Views{index}.getSampleMap();keep=false(1,numel(selection));
                for sample=1:numel(selection)
                    keep(sample)=any(map.Cohort==string(selection(sample).Cohort) & ...
                        map.OriginalRow==selection(sample).OriginalRow);
                end
                obj.Views{index}.selectSamples(selection(keep));
            end
        end
        function releaseGuard(obj)
            obj.Updating=false;
        end
        function synchronizeComponent(obj,sourceIndex)
            if obj.Updating || ~isvalid(obj.Views{sourceIndex}),return;end
            obj.Updating=true;cleanup=onCleanup(@()obj.releaseGuard()); %#ok<NASGU>
            component=obj.Views{sourceIndex}.Component;
            for index=1:numel(obj.Views)
                view=obj.Views{index};
                if index~=sourceIndex && isvalid(view) && ismethod(view,'setComponent') && ...
                        isprop(view,'Components') && ismember(component,view.Components)
                    view.setComponent(component);
                end
            end
        end
    end
end
