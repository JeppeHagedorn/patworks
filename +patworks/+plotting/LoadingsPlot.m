classdef LoadingsPlot < patworks.plotting.BasePlot
    %LoadingsPlot - Plot selected loading components against feature coordinates
    %   OBJ = LoadingsPlot(P) displays the first column of P, with variables
    %   in rows. Default feature coordinates are 1 through size(P,1).
    %
    %   Components=[I J] selects positive one-based component columns.
    %   FeatureNames supplies numeric coordinates or text tick labels.
    %   ComponentLabel="PC" and optional ExplainedVariance=V annotate
    %   component labels and legend entries with explained variance.
    %
    %   SHOW and render accept LineWidth=1.5 and Alpha=0.88, plus Color,
    %   LineStyle, Marker, and MarkerSize. XLim rescales the visible Y range
    %   unless YLim is supplied.
    %
    %   See also ScoresPlot, ExplainedVariancePlot
    properties (SetAccess=private)
        Loadings
        FeatureNames
        Components
        ComponentLabel
        ExplainedVariance = []
    end
    methods
        function obj = LoadingsPlot(loadings,options)
            arguments
                loadings {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
                options.FeatureNames = []
                options.Components {mustBeNumeric,mustBeReal,mustBeInteger,mustBeNonnegative} = 1
                options.ComponentLabel {mustBeTextScalar} = 'PC'
                options.ExplainedVariance = []
            end
            if ~ismatrix(loadings) || (~isempty(options.Components) && ~isvector(options.Components)) || ...
                    any(options.Components<1 | options.Components>size(loadings,2))
                error('patworks:plotting:InvalidComponents','Select available one-based loading columns.');
            end
            obj.Loadings = double(loadings);
            obj.Components = double(options.Components(:).');
            obj.ComponentLabel = options.ComponentLabel;
            if ~isempty(options.ExplainedVariance)
                obj.ExplainedVariance = double(options.ExplainedVariance(:).');
            end
            obj.FeatureNames = (1:size(loadings,1)).';
            if ~isempty(options.FeatureNames)
                if ~isvector(options.FeatureNames) || numel(options.FeatureNames)~=size(loadings,1)
                    error('patworks:plotting:InvalidDimensions','FeatureNames must match the number of loading rows.');
                end
                obj.FeatureNames = options.FeatureNames(:);
            end
        end
        function data = getData(obj)
            data = struct('X',obj.featureCoordinates(), ...
                'Y',obj.Loadings(:,obj.Components),'Components',obj.Components);
        end
    end
    methods (Access=protected)
        function dimensions = defaultFigureSize(~)
            dimensions = patworks.plotting.Style.SpectralFigSize;
        end
        function mode = axesMode(~)
            mode = "spectral";
        end
        function labels = defaultLabels(obj)
            names = string(obj.ComponentLabel)+string(obj.Components);
            if isempty(obj.Components)
                titleText = "Loadings";
            elseif isscalar(obj.Components)
                titleText = obj.formatCompLabel(obj.Components(1))+" Loadings";
            else
                titleText = "Loadings: "+join(names,", ");
            end
            labels = struct('XLabel','Spectral Variable','YLabel','Loading','Title',titleText);
        end
        function renderCore(obj,ax,options)
            S = patworks.plotting.Style;
            x = obj.featureCoordinates();
            options.LineWidth = patworks.plotting.internal.option(options,'LineWidth',S.LineWidth);
            options.Alpha = patworks.plotting.internal.option(options,'Alpha',0.88);
            zeroRgb = patworks.plotting.internal.colorRgb(S.ZeroLineColor);
            yline(ax,0,'-','Color',zeroRgb,'Alpha',0.45,'LineWidth',0.9, ...
                'HandleVisibility','off','HitTest','off','PickableParts','none');
            for component = obj.Components
                rowOptions = options;
                compName = obj.formatCompLabel(component);
                rowOptions.Label = compName;
                rowOptions.DataTipRows = {'Component',compName};
                rowOptions.XTipLabel = 'Variable';
                rowOptions.YTipLabel = 'Loading';
                patworks.plotting.internal.lineData(ax,x,obj.Loadings(:,component),rowOptions);
            end
            if ~isnumeric(obj.FeatureNames)
                names = unique(string(obj.FeatureNames),'stable');
                xticks(ax,1:numel(names));
                xticklabels(ax,names);
            end
            if isfield(options,'XLim') && ~isempty(options.XLim) && ...
                    (~isfield(options,'YLim') || isempty(options.YLim))
                ylim(ax,patworks.plotting.calculateYLimForXLim(x, ...
                    obj.Loadings(:,obj.Components),options.XLim));
            end
            if numel(obj.Components)>1
                lgdLoc = patworks.plotting.internal.chooseCorner(ax, ...
                    Prefer=["northwest","northeast","southwest","southeast"]);
                patworks.plotting.internal.updateLegend(ax,'Location',char(lgdLoc));
            end
        end
    end
    methods (Access=private)
        function x = featureCoordinates(obj)
            if isnumeric(obj.FeatureNames)
                x = double(obj.FeatureNames);
            else
                [~,~,groups] = unique(string(obj.FeatureNames),'stable');
                x = double(groups);
            end
        end
        function label = formatCompLabel(obj,comp)
            label = string(obj.ComponentLabel)+string(comp);
            if numel(obj.ExplainedVariance) >= comp && isfinite(obj.ExplainedVariance(comp))
                label = sprintf('%s (%.1f%%)',label,100*obj.ExplainedVariance(comp));
                label = string(label);
            end
        end
    end
end
