classdef ScoresPlot < patworks.plotting.BasePlot
    %ScoresPlot - Draw a scatter of two score components
    %   Lower-level drawing class used by the inspectors; for a standard
    %   figure use patworks.plot.scores. OBJ = patworks.plotting.ScoresPlot(T)
    %   holds a score matrix (samples in rows) and OBJ.show() draws columns 1
    %   and 2 with origin lines and data tips.
    %
    %   Options:
    %       Components         - the two columns to plot (default [1 2])
    %       ComponentLabel     - "PC" (default) or "LV" in the axis labels
    %       ExplainedVariance  - fraction per component (0.642 is shown as
    %                            "PC1 (64.2%)")
    %       ExplainedYVariance - fraction of Y per component (PLS), shown as
    %                            "LV1 (58.4% X, 71.2% Y)"
    %       ConfidenceEllipse  - true for a 95 % ellipse, or a probability.
    %                            It is the data ellipse of the plotted
    %                            points (addConfidenceEllipse), slightly
    %                            narrower than the Hotelling T2 limit of
    %                            patworks.plot.scores and the inspectors
    %       ColorBy, ColorMode, Colormap, ColorbarLabel ('Value') - group
    %                            labels or a continuous viridis scale
    %       SampleIDs          - names shown in data tips
    %       Annotations        - text written next to each point
    %       Label ('Data'), Color - legend entry and marker color
    %       ShowOrigin         - draw the zero lines (default true)
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       pca = fit(patworks.decomposition.PCA(NumComponents=3), cal.X);
    %       v = patworks.plotting.ScoresPlot(pca.XScores, ExplainedVariance=pca.ExplainedVarianceRatio, ColorBy=cal.Y(:, 1), ConfidenceEllipse=true);
    %       v.show(Visible="off");
    %
    %   See also patworks.plot.scores, LoadingsPlot, addConfidenceEllipse
    properties (SetAccess=private)
        Scores
        Components
        ComponentLabel = "PC"
        ExplainedVariance = []
        ExplainedYVariance = []
        SampleIDs = []
        ShowOrigin = true
        ColorBy
        Annotations
        Label
        Color
        Colormap
        ConfidenceLevel
        ColorMode
        ColorbarLabel
        IsCategorical
    end
    methods
        function obj = ScoresPlot(scores,options)
            arguments
                scores {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
                options.Components (1,2) {mustBeNumeric,mustBeReal,mustBeInteger,mustBePositive} = [1 2]
                options.ComponentLabel {mustBeTextScalar} = 'PC'
                options.ExplainedVariance = []
                options.ExplainedYVariance = []
                options.SampleIDs = []
                options.ShowOrigin (1,1) logical = true
                options.ColorBy = []
                options.Annotations = []
                options.Label {mustBeTextScalar} = 'Data'
                options.Color = []
                options.Colormap = []
                options.ConfidenceEllipse = []
                options.ColorMode = []
                options.ColorbarLabel {mustBeTextScalar} = 'Value'
            end
            if ~ismatrix(scores) || any(options.Components>size(scores,2)) || ...
                    options.Components(1)==options.Components(2)
                error('patworks:plotting:InvalidComponents','Choose two distinct available score columns.');
            end
            obj.Scores = double(scores);
            obj.Components = double(options.Components);
            obj.ComponentLabel = string(options.ComponentLabel);
            if ~isempty(options.ExplainedVariance)
                obj.ExplainedVariance = double(options.ExplainedVariance(:).');
            end
            if ~isempty(options.ExplainedYVariance)
                obj.ExplainedYVariance = double(options.ExplainedYVariance(:).');
            end
            obj.SampleIDs = options.SampleIDs;
            obj.ShowOrigin = options.ShowOrigin;
            obj.ColorBy = options.ColorBy;
            obj.Annotations = options.Annotations;
            obj.Label = options.Label;
            obj.Color = options.Color;
            obj.ColorMode = options.ColorMode;
            obj.ColorbarLabel = options.ColorbarLabel;
            info = patworks.plotting.internal.coloring(options.ColorBy, ...
                size(scores,1),options.ColorMode,options.Colormap);
            obj.Colormap = info.Colormap;
            obj.IsCategorical = info.IsCategorical;
            obj.ConfidenceLevel = [];
            if isequal(options.ConfidenceEllipse,true)
                obj.ConfidenceLevel = 0.95;
            elseif ~isempty(options.ConfidenceEllipse) && options.ConfidenceEllipse~=0
                obj.ConfidenceLevel = double(options.ConfidenceEllipse);
            end
        end
        function data = getData(obj)
            data = struct('X',obj.Scores(:,obj.Components(1)), ...
                'Y',obj.Scores(:,obj.Components(2)), ...
                'Components',obj.Components,'ConfidenceLevel',obj.ConfidenceLevel);
        end
    end
    methods (Access=protected)
        function dimensions = defaultFigureSize(~)
            dimensions = patworks.plotting.Style.SquareFigSize;
        end
        function mode = axesMode(~)
            mode = "scatter";
        end
        function labels = defaultLabels(obj)
            labels = struct('XLabel',obj.formatAxisLabel(obj.Components(1)), ...
                'YLabel',obj.formatAxisLabel(obj.Components(2)));
        end
        function renderCore(obj,ax,options)
            S = patworks.plotting.Style;
            if obj.ShowOrigin && isempty(findobj(ax,'Tag','PATworksScoreOrigin'))
                zeroRgb = patworks.plotting.internal.colorRgb(S.ZeroLineColor);
                xline(ax,0,':','Color',zeroRgb,'Alpha',0.45,'LineWidth',0.9, ...
                    'HandleVisibility','off','HitTest','off','PickableParts','none', ...
                    'Tag','PATworksScoreOrigin');
                yline(ax,0,':','Color',zeroRgb,'Alpha',0.45,'LineWidth',0.9, ...
                    'HandleVisibility','off','HitTest','off','PickableParts','none', ...
                    'Tag','PATworksScoreOrigin');
            end
            defaults = struct;
            defaults.ColorBy = obj.ColorBy;
            defaults.ColorMode = obj.ColorMode;
            defaults.Colormap = obj.Colormap;
            defaults.ColorbarLabel = obj.ColorbarLabel;
            defaults.Color = obj.Color;
            defaults.Label = obj.Label;
            defaults.SampleIDs = obj.SampleIDs;
            defaults.XTipLabel = obj.ComponentLabel + string(obj.Components(1));
            defaults.YTipLabel = obj.ComponentLabel + string(obj.Components(2));
            fields = fieldnames(options);
            for index = 1:numel(fields)
                defaults.(fields{index}) = options.(fields{index});
            end
            x = obj.Scores(:,obj.Components(1));
            y = obj.Scores(:,obj.Components(2));
            patworks.plotting.internal.scatterData(ax,x,y,defaults);
            if ~isempty(obj.ConfidenceLevel)
                edge = obj.Color;
                if isempty(edge)
                    edge = S.ThresholdColor;
                end
                patworks.plotting.addConfidenceEllipse(ax,x,y, ...
                    Confidence=obj.ConfidenceLevel,EdgeColor=edge, ...
                    LineWidth=1.3,LineStyle='--',Alpha=0.85, ...
                    Label=sprintf('%.0f%% Confidence Ellipse',100*obj.ConfidenceLevel));
                patworks.plotting.internal.updateLegend(ax);
            end
            if ~isempty(obj.Annotations)
                patworks.plotting.annotatePoints(ax,x,y,obj.Annotations, ...
                    FontSize=S.AnnotationFontSize-1,Offset=[5 5]);
            end
        end
    end
    methods (Access=private)
        function textOut = formatAxisLabel(obj,comp)
            base = sprintf('%s%d',char(obj.ComponentLabel),comp);
            hasX = numel(obj.ExplainedVariance) >= comp && isfinite(obj.ExplainedVariance(comp));
            hasY = numel(obj.ExplainedYVariance) >= comp && isfinite(obj.ExplainedYVariance(comp));
            if hasX && hasY
                textOut = sprintf('%s (%.1f%% X, %.1f%% Y)',base, ...
                    100*obj.ExplainedVariance(comp),100*obj.ExplainedYVariance(comp));
            elseif hasX
                textOut = sprintf('%s (%.1f%%)',base,100*obj.ExplainedVariance(comp));
            else
                textOut = base;
            end
        end
    end
end
