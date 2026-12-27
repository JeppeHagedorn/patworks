classdef ExplainedVariancePlot < patworks.plotting.BasePlot
    %ExplainedVariancePlot - Draw explained variance per component and cumulated
    %   Lower-level drawing class used by the inspectors; for a standard
    %   figure use patworks.plot.scree. OBJ = patworks.plotting.
    %   ExplainedVariancePlot(R) holds the explained-variance fractions R
    %   (one per component) and OBJ.show() draws them as bars with the
    %   cumulative sum as a line.
    %
    %   Options:
    %       Threshold - horizontal target line on the cumulative curve
    %                   (default 0.95; [] for none)
    %       show/render also take BarOptions (with Width, EdgeColor),
    %       LineOptions and ThresholdOptions structs (Color, Alpha, LineStyle,
    %       LineWidth, Marker, MarkerSize) and the BasePlot options
    %
    %   Example:
    %       v = patworks.plotting.ExplainedVariancePlot([0.62 0.21 0.09 0.04], Threshold=0.9);
    %       v.show(Visible="off");
    %
    %   See also patworks.plot.scree, ScoresPlot, LoadingsPlot
    properties (SetAccess=private)
        ExplainedVarianceRatio
        CumulativeVariance
        Threshold
    end
    methods
        function obj = ExplainedVariancePlot(ratios,options)
            arguments
                ratios {mustBeNumeric,mustBeReal,mustBeFinite,mustBeVector,mustBeNonempty}
                options.Threshold = 0.95
            end
            if ~isempty(options.Threshold) && (~isnumeric(options.Threshold) || ...
                    ~isscalar(options.Threshold) || ~isreal(options.Threshold) || ...
                    options.Threshold<=0 || options.Threshold>1 || isnan(options.Threshold))
                error('patworks:plotting:InvalidThreshold','Threshold must be in (0,1] or empty.');
            end
            obj.ExplainedVarianceRatio = double(ratios(:).');
            obj.CumulativeVariance = cumsum(obj.ExplainedVarianceRatio);
            obj.Threshold = options.Threshold;
        end
        function data = getData(obj)
            data = struct('X',1:numel(obj.ExplainedVarianceRatio), ...
                'Y',obj.ExplainedVarianceRatio,'Cumulative',obj.CumulativeVariance, ...
                'Threshold',obj.Threshold);
        end
    end
    methods (Access=protected)
        function labels = defaultLabels(~)
            labels = struct('Title','Explained Variance','XLabel','Component', ...
                'YLabel','Explained Variance Ratio');
        end
        function mode = axesMode(~)
            mode = "bar";
        end
        function renderCore(obj,ax,options)
            S = patworks.plotting.Style;
            get = @patworks.plotting.internal.option;
            barOptions = get(options,'BarOptions',struct);
            lineOptions = get(options,'LineOptions',struct);
            thresholdOptions = get(options,'ThresholdOptions',struct);
            components = 1:numel(obj.ExplainedVarianceRatio);
            color = patworks.plotting.internal.colorRgb(get(barOptions,'Color',S.DatasetColors.train));
            bars = bar(ax,components,obj.ExplainedVarianceRatio,get(barOptions,'Width',0.68), ...
                'FaceColor',color,'EdgeColor',patworks.plotting.internal.colorRgb(get(barOptions,'EdgeColor',color)), ...
                'FaceAlpha',get(barOptions,'Alpha',0.65), ...
                'LineWidth',get(barOptions,'LineWidth',0.6), ...
                'LineStyle',get(barOptions,'LineStyle','-'),'DisplayName','Individual');
            patworks.plotting.internal.attachDataTips(bars, ...
                {'Individual (%)',100*obj.ExplainedVarianceRatio(:); ...
                 'Cumulative (%)',100*obj.CumulativeVariance(:)}, ...
                XLabel='Component',YLabel='Ratio');
            lineColor = patworks.plotting.internal.colorRgb(get(lineOptions,'Color',S.DatasetColors.test));
            lineOptions.Color = lineColor;
            lineOptions.Marker = get(lineOptions,'Marker','o');
            lineOptions.LineStyle = get(lineOptions,'LineStyle','-');
            lineOptions.LineWidth = get(lineOptions,'LineWidth',1.8);
            lineOptions.MarkerSize = get(lineOptions,'MarkerSize',6);
            lineOptions.Label = 'Cumulative';
            lineOptions.DataTipRows = {'Individual (%)',100*obj.ExplainedVarianceRatio(:); ...
                'Cumulative (%)',100*obj.CumulativeVariance(:)};
            lineOptions.XTipLabel = 'Component';
            lineOptions.YTipLabel = 'Cumulative Ratio';
            cumulative = patworks.plotting.internal.lineData( ...
                ax,components,obj.CumulativeVariance,lineOptions);
            if isprop(cumulative,'MarkerFaceColor')
                cumulative.MarkerFaceColor = lineColor;
            end
            legendHandles = gobjects(1,2+~isempty(obj.Threshold));
            legendHandles(1) = cumulative;
            if ~isempty(obj.Threshold)
                threshColor = patworks.plotting.internal.colorRgb( ...
                    get(thresholdOptions,'Color',S.ThresholdColor));
                threshStyle = get(thresholdOptions,'LineStyle','--');
                threshAlpha = get(thresholdOptions,'Alpha',0.75);
                threshWidth = get(thresholdOptions,'LineWidth',1.4);
                thresholdLine = yline(ax,obj.Threshold,threshStyle, ...
                    'Color',threshColor,'Alpha',threshAlpha,'LineWidth',threshWidth, ...
                    'DisplayName',sprintf('%g%% Threshold',100*obj.Threshold));
                legendHandles(2) = thresholdLine;
            end
            if numel(components) <= 20
                xticks(ax,components);
            end
            ylim(ax,[0 max(1.05,max(obj.CumulativeVariance)*1.05)]);
            legendHandles(end) = bars;
            % Right of the middle: above the last bars, below the cumulative line.
            patworks.plotting.internal.enableInteractiveLegend(ax,legendHandles,'Location','east');
            showMetrics = get(options,'ShowMetrics',true);
            if showMetrics
                summaryLines = string(sprintf('Components: %d | Total: %.1f%%', ...
                    numel(components),100*obj.CumulativeVariance(end)));
                if ~isempty(obj.Threshold)
                    reached = find(obj.CumulativeVariance >= obj.Threshold,1,'first');
                    if ~isempty(reached)
                        summaryLines = summaryLines + string(sprintf(' (>=%g%% at #%d)', ...
                            100*obj.Threshold,reached));
                    end
                end
                patworks.plotting.internal.metricsBox(ax,summaryLines,Location="northwest");
            end
        end
    end
end
