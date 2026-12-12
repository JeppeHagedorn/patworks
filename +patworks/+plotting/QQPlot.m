classdef QQPlot < patworks.plotting.BasePlot
    %QQPlot - Compare residual quantiles with a normal distribution
    %   Lower-level drawing class used by the inspectors; patworks.plot has no
    %   Q-Q view (use patworks.plot.residuals for residual plots).
    %   OBJ = patworks.plotting.QQPlot(R) draws the ordered residuals R (at
    %   least three) against normal quantiles (Filliben plotting positions)
    %   with a least-squares reference line.
    %
    %   Plotting positions (Filliben 1975): p_n = 0.5^(1/n), p_1 = 1 - p_n
    %   and p_i = (i - 0.3175)/(n + 0.365) for 1 < i < n, the approximate
    %   medians of the uniform order statistics; the theoretical quantiles
    %   are q_i = Phi^-1(p_i). The reference line y = a + b*q is the
    %   least-squares fit of the sorted residuals on q.
    %
    %   Band (AddConfidenceBand=LEVEL): a POINTWISE normal order-statistic
    %   band around the reference line, with the order-statistic standard
    %   error of Fox (2016), the formula qqPlot in R's car package uses:
    %       se_i = (b/phi(q_i)) * sqrt(p_i*(1 - p_i)/n)
    %       band_i = a + b*q_i -/+ z_{(1+LEVEL)/2} * se_i
    %   with phi the standard normal density and the slope b the estimate
    %   of sigma. It is the asymptotic standard error of the i-th order
    %   statistic of a normal sample, so each point has probability about
    %   LEVEL of falling inside at its own position; it is not a
    %   simultaneous band, and some of n points outside is expected. Only
    %   the formula is shared with car::qqPlot: it evaluates it at
    %   ppoints(n) positions around a quartile (or robust) line, this class
    %   at the Filliben positions around the least-squares line, so the
    %   plotted band differs from car's for the same residuals.
    %
    %   Options:
    %       Response          - response column when R is a matrix (default 1)
    %       AddReferenceLine  - draw the fitted line (default true)
    %       AddConfidenceBand - [] or false (default, none), a probability, or
    %                           true for 0.95: the pointwise band above
    %       Annotations       - text written next to each point
    %       Label ("Residuals"), Color ("#4E79A7") - legend entry and color
    %
    %   Properties:
    %       TheoreticalQuantiles, SampleQuantiles, Slope, Intercept, RValue,
    %       and the options above
    %
    %   Example:
    %       r = 0.1*sin((1:40)') + 0.02*(1:40)'/40;
    %       v = patworks.plotting.QQPlot(r, AddConfidenceBand=0.95);
    %       v.show(Visible="off");
    %       disp(v.RValue)
    %
    %   References:
    %       Filliben JJ (1975). The probability plot correlation coefficient
    %       test for normality. Technometrics 17:111-117.
    %       Fox J (2016). Applied Regression Analysis and Generalized Linear
    %       Models, 3rd ed., Sage, section 3.1.3 (pointwise Q-Q envelope).
    %
    %   See also ResidualDistributionPlot, YResidualsPlot, patworks.plot.residuals
    properties (SetAccess=private)
        Residuals
        Response = 1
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
        Probabilities
    end
    methods
        function obj = QQPlot(residuals,options)
            arguments
                residuals {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
                options.Response (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger} = 1
                options.Annotations = []
                options.Label {mustBeTextScalar} = "Residuals"
                options.Color = "#4E79A7"
                options.AddReferenceLine (1,1) {mustBeA(options.AddReferenceLine,'logical')} = true
                options.AddConfidenceBand = []
            end
            if numel(residuals)<3
                error('patworks:plotting:TooFewSamples','Need at least three residuals.');
            end
            [obj.Values,obj.Multivariate] = patworks.plotting.internal.diagnosticTarget(residuals,options.Response);
            obj.Residuals = residuals;
            obj.Response = options.Response;
            obj.Annotations = options.Annotations;
            obj.Label = string(options.Label);
            obj.Color = options.Color;
            obj.AddReferenceLine = options.AddReferenceLine;
            obj.AddConfidenceBand = options.AddConfidenceBand;
            n = numel(obj.Values);
            % Filliben (1975) order-statistic medians; 0.3175 and 0.365
            % are his constants for the interior positions.
            probabilities = zeros(n,1);
            probabilities(end) = 0.5^(1/n);
            probabilities(1) = 1-probabilities(end);
            if n>2
                probabilities(2:end-1) = ((2:n-1).'-0.3175)/(n+0.365);
            end
            obj.Probabilities = probabilities;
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
            % false hides the band like [].
            if ~isempty(obj.AddConfidenceBand) && ~isequal(obj.AddConfidenceBand, false)
                level = obj.AddConfidenceBand;
                if islogical(level)
                    level = .95;
                end
                p = (1+double(level))/2;
                z = NaN;
                if p>=0 && p<=1
                    z = -sqrt(2)*erfcinv(2*p);
                end
                % Pointwise order-statistic band (Fox 2016; car::qqPlot's
                % formula, at Filliben positions and the OLS line):
                % se_i = (sigma/phi(q_i))*sqrt(p_i(1-p_i)/n), sigma
                % estimated by the slope of the reference line.
                q = obj.TheoreticalQuantiles;
                positions = obj.Probabilities;
                density = exp(-q.^2/2)/sqrt(2*pi);
                se = abs(obj.Slope)./density.*sqrt(positions.*(1-positions)/numel(obj.Values));
                center = obj.Slope*q+obj.Intercept;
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
                shownTarget = obj.Response;
                if shownTarget < 0   % counted from the last response
                    shownTarget = size(obj.Residuals,2)+shownTarget+1;
                end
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
                    'DisplayName',sprintf('%g%% Pointwise Normal Band',100*data.ConfidenceLevel));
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
                % The points are drawn in order of residual size; the
                % annotations come in sample order.
                annotations = obj.Annotations;
                if numel(annotations) == numel(sortOrder)
                    annotations = annotations(sortOrder);
                end
                patworks.plotting.annotatePoints(ax,data.X,data.Y,annotations);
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
