classdef QQPlot < patworks.plotting.BasePlot
    %QQPlot - Compare residual quantiles with a normal distribution
    %   OBJ = QQPlot(R) uses SciPy's Filliben plotting positions and a
    %   least-squares reference line. At least three residuals are required.
    %
    %   OBJ = QQPlot(R,TargetIndex=K,Annotations=A,Label=L,Color=C)
    %   selects a one-based response column and point annotations.
    %
    %   OBJ = QQPlot(...,AddReferenceLine=false,AddConfidenceBand=P)
    %   controls the fitted line and optional confidence band. Empty P
    %   disables the band. Either logical value selects 95%, as upstream.
    %
    %   QQPlot functions:
    %       show, render - Create or compose native MATLAB graphics
    %       getData      - Return quantiles, regression and band arrays
    %
    %   QQPlot properties:
    %       Residuals, TargetIndex, Annotations, Label, Color - Input settings
    %       AddReferenceLine, AddConfidenceBand - Decoration settings
    %       TheoreticalQuantiles, SampleQuantiles - Ordered quantile values
    %       Slope, Intercept, RValue - Fitted reference-line statistics
    %
    %   See also ResidualDistributionPlot, YResidualsPlot
    properties (SetAccess=private)
        Residuals
        TargetIndex = 1
        Annotations = []
        Label = "Residuals"
        Color = "#4E79A7"
        AddReferenceLine = true
        AddConfidenceBand = []
        TheoreticalQuantiles
        SampleQuantiles
        Slope
        Intercept
        RValue
    end
    properties (Access=private)
        Multivariate = false
        Values
    end
    methods
        function obj = QQPlot(residuals,options)
            arguments
                residuals {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
                options.TargetIndex (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger} = 1
                options.Annotations = []
                options.Label {mustBeTextScalar} = "Residuals"
                options.Color = "#4E79A7"
                options.AddReferenceLine (1,1) {mustBeA(options.AddReferenceLine,'logical')} = true
                options.AddConfidenceBand = []
            end
            if numel(residuals)<3
                error('patworks:plotting:TooFewSamples','Need at least three residuals.');
            end
            [obj.Values,obj.Multivariate] = patworks.plotting.internal.diagnosticTarget(residuals,options.TargetIndex);
            obj.Residuals = residuals;
            obj.TargetIndex = options.TargetIndex;
            obj.Annotations = options.Annotations;
            obj.Label = string(options.Label);
            obj.Color = options.Color;
            obj.AddReferenceLine = options.AddReferenceLine;
            obj.AddConfidenceBand = options.AddConfidenceBand;
            n = numel(obj.Values);
            probabilities = zeros(n,1);
            probabilities(end) = 0.5^(1/n);
            probabilities(1) = 1-probabilities(end);
            if n>2
                probabilities(2:end-1) = ((2:n-1).'-0.3175)/(n+0.365);
            end
            obj.TheoreticalQuantiles = -sqrt(2)*erfcinv(2*probabilities);
            obj.SampleQuantiles = sort(obj.Values);
            dx = obj.TheoreticalQuantiles-mean(obj.TheoreticalQuantiles);
            dy = obj.SampleQuantiles-mean(obj.SampleQuantiles);
            obj.Slope = (dx.'*dy)/(dx.'*dx);
            obj.Intercept = mean(obj.SampleQuantiles)-obj.Slope*mean(obj.TheoreticalQuantiles);
            obj.RValue = (dx.'*dy)/sqrt((dx.'*dx)*(dy.'*dy));
        end
        function data = getData(obj)
            data = struct('X',obj.TheoreticalQuantiles,'Y',obj.SampleQuantiles, ...
                'Slope',obj.Slope,'Intercept',obj.Intercept,'RValue',obj.RValue, ...
                'ReferenceX',[min(obj.TheoreticalQuantiles);max(obj.TheoreticalQuantiles)], ...
                'BandLower',[],'BandUpper',[],'ConfidenceLevel',[]);
            data.ReferenceY = obj.Slope*data.ReferenceX+obj.Intercept;
            if ~isempty(obj.AddConfidenceBand)
                level = obj.AddConfidenceBand;
                if islogical(level)
                    level = .95;
                end
                p = (1+double(level))/2;
                z = NaN;
                if p>=0 && p<=1
                    z = -sqrt(2)*erfcinv(2*p);
                end
                se = std(obj.Values,1)*sqrt(1/numel(obj.Values)+ ...
                    obj.TheoreticalQuantiles.^2/sum(obj.TheoreticalQuantiles.^2));
                center = obj.Slope*obj.TheoreticalQuantiles+obj.Intercept;
                data.BandLower = center-z*se;
                data.BandUpper = center+z*se;
                data.ConfidenceLevel = level;
            end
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
            text = "Normal Q-Q Plot";
            if obj.Multivariate
                shownTarget = obj.TargetIndex+double(obj.TargetIndex<0);
                text = text+" (Target "+string(shownTarget)+")";
            end
            labels = struct('Title',text,'XLabel',"Theoretical Normal Quantiles",'YLabel',"Ordered Residuals");
        end
        function renderCore(obj,ax,options)
            S = patworks.plotting.Style;
            data = obj.getData();
            hadLegend = ~isempty(ax.Legend) && isgraphics(ax.Legend);
            threshRgb = patworks.plotting.internal.colorRgb(S.ThresholdColor);
            if ~isempty(data.BandLower)
                bandPatch = patch(ax,[data.X;flipud(data.X)],[data.BandLower;flipud(data.BandUpper)], ...
                    threshRgb,'FaceAlpha',0.14,'EdgeColor','none', ...
                    'DisplayName',sprintf('%.0f%% Confidence Band',100*data.ConfidenceLevel));
                bandPatch.HitTest = 'off';
                bandPatch.PickableParts = 'none';
            end
            if obj.AddReferenceLine
                label = sprintf('Normal Fit (R² = %.3f)',obj.RValue^2);
                patworks.plotting.internal.lineData(ax,data.ReferenceX,data.ReferenceY, ...
                    struct('Color',S.DatasetColors.test,'Alpha',0.9,'LineWidth',1.8,'Label',label));
            end
            [~,sortOrder] = sort(obj.Values);
            settings = options;
            settings.Color = obj.Color;
            settings.Label = obj.Label;
            settings.SampleIDs = compose("Sample %d",sortOrder);
            settings.XTipLabel = 'Theoretical Quantile';
            settings.YTipLabel = 'Residual Quantile';
            settings.Alpha = patworks.plotting.internal.option(options,'Alpha',S.MarkerAlpha);
            settings.SizeData = patworks.plotting.internal.option(options,'SizeData',S.MarkerSize);
            settings.EdgeColor = patworks.plotting.internal.option(options,'EdgeColor','white');
            settings.LineWidth = patworks.plotting.internal.option(options,'LineWidth',0.6);
            patworks.plotting.internal.scatterData(ax,data.X,data.Y,settings);
            if ~isempty(obj.Annotations)
                patworks.plotting.annotatePoints(ax,data.X,data.Y,obj.Annotations);
            end
            showMetrics = patworks.plotting.internal.option(options,'ShowMetrics',true);
            if showMetrics && isfinite(obj.RValue)
                patworks.plotting.internal.metricsBox(ax, ...
                    sprintf('n = %d | R² = %.3f | Slope = %.3g', ...
                    numel(obj.Values),obj.RValue^2,obj.Slope), ...
                    Location="southeast");
            end
            if ~hadLegend && obj.Label=="Residuals" && isempty(data.BandLower)
                legend(ax,'off');
            else
                patworks.plotting.internal.updateLegend(ax);
            end
        end
    end
end
