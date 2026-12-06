classdef LoadingsPlot < patworks.plotting.BasePlot
    %LoadingsPlot - Draw loading vectors against the variable axis
    %   Lower-level drawing class used by the inspectors; for a standard
    %   figure use patworks.plot.loadings. OBJ = patworks.plotting.
    %   LoadingsPlot(P) holds a loading matrix (variables in rows, components
    %   in columns) and OBJ.show() draws the selected components as lines.
    %
    %   Options:
    %       Components        - columns to draw (default 1)
    %       FeatureNames      - axis values, or text tick labels (default 1..p)
    %       ComponentLabel    - "PC" (default) or "LV" in the legend
    %       ValueLabel        - name of the plotted quantity, used for the y
    %                           label and the data tips ("Loading"; e.g.
    %                           "X weight" or "Regression coefficient")
    %       ExplainedVariance - fraction per component, added to the legend
    %                           as a percentage
    %       show/render also take LineWidth (1.5), Alpha (0.88), Color,
    %       LineStyle, Marker, MarkerSize and the BasePlot options; XLim
    %       rescales the y axis unless YLim is given
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       pca = fit(patworks.decomposition.PCA(NumComponents=3), cal.X);
    %       v = patworks.plotting.LoadingsPlot(pca.XLoadings, Components=1:2, FeatureNames=cal.Axis);
    %       v.show(Visible="off");
    %
    %   See also patworks.plot.loadings, ScoresPlot, ExplainedVariancePlot
    properties (SetAccess=private)
        Loadings
        FeatureNames
        Components
        ComponentLabel
        ExplainedVariance = []
        ValueLabel = "Loading"
    end
    methods
        function obj = LoadingsPlot(loadings,options)
            arguments
                loadings {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
                options.FeatureNames = []
                options.Components {mustBeNumeric,mustBeReal,mustBeInteger,mustBeNonnegative} = 1
                options.ComponentLabel {mustBeTextScalar} = 'PC'
                options.ExplainedVariance = []
                options.ValueLabel {mustBeTextScalar} = 'Loading'
            end
            if ~ismatrix(loadings) || (~isempty(options.Components) && ~isvector(options.Components)) || ...
                    any(options.Components<1 | options.Components>size(loadings,2))
                error('patworks:plotting:InvalidComponents','Select available one-based loading columns.');
            end
            obj.Loadings = double(loadings);
            obj.Components = double(options.Components(:).');
            obj.ComponentLabel = options.ComponentLabel;
            if strlength(string(options.ValueLabel)) > 0
                obj.ValueLabel = string(options.ValueLabel);
            end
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
            if obj.ValueLabel ~= "Loading"
                % Another quantity (weights, coefficients): name it as given.
                titleText = obj.ValueLabel;
                if isscalar(obj.Components)
                    titleText = titleText+": "+obj.formatCompLabel(obj.Components(1));
                elseif ~isempty(obj.Components)
                    titleText = titleText+": "+join(names,", ");
                end
            elseif isempty(obj.Components)
                titleText = "Loadings";
            elseif isscalar(obj.Components)
                titleText = obj.formatCompLabel(obj.Components(1))+" Loadings";
            else
                titleText = "Loadings: "+join(names,", ");
            end
            labels = struct('XLabel','Spectral Variable', ...
                'YLabel',char(obj.ValueLabel),'Title',titleText);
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
                rowOptions.YTipLabel = char(obj.ValueLabel);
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
