classdef SelectionLink < handle
    %SelectionLink - Synchronize sample selection across diagnostic views
    %   LINK = SelectionLink(VIEWS) links a cell vector of diagnostic
    %   displays exposing Selection, getSampleMap and selectSamples.
    %   Keep LINK to retain synchronization; DELETE(LINK) disconnects it.
    %
    %   Selection uses cohort and original row. Samples absent from a
    %   destination view are omitted there. No data are deleted or fitted.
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
