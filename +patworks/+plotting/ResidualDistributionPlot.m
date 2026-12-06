classdef ResidualDistributionPlot < patworks.plotting.BasePlot
    %ResidualDistributionPlot - Draw a histogram of residuals with a normal curve
    %   Lower-level drawing class used by the inspectors; patworks.plot has no
    %   histogram view (use patworks.plot.residuals for residual plots).
    %   OBJ = patworks.plotting.ResidualDistributionPlot(R) draws a density
    %   histogram of the residuals R (at least three) with the fitted normal
    %   curve and a box with mean, SD, skewness and kurtosis.
    %
    %   Options:
    %       Response       - response column when R is a matrix (default 1;
    %                        negative counts from the last column)
    %       Bins           - number of bins, edges, or a rule: "auto"
    %                        (default), "fd", "doane", "scott", "rice",
    %                        "sturges", "sqrt"
    %       Density        - normalise to a density (default true)
    %       AddNormalCurve - draw the normal curve (default true)
    %       ShowMetrics    - draw the statistics box (default true)
    %       Color ("#4E79A7"), Alpha (0.6) - bar appearance
    %
    %   Properties:
    %       Mean, Std (sample SD), Skewness (biased), Kurtosis (excess), and
    %       the options above
    %
    %   Notes:
    %       TargetIndex= (option and property) is a deprecated alias of Response.
    %       AddStats= (option and property) is a deprecated alias of ShowMetrics.
    %
    %   Example:
    %       r = 0.1*sin((1:60)') + 0.05*cos(3*(1:60)');
    %       v = patworks.plotting.ResidualDistributionPlot(r, Bins=12);
    %       v.show(Visible="off");
    %       disp([v.Mean v.Std])
    %
    %   See also QQPlot, YResidualsPlot, patworks.plot.residuals

    properties (SetAccess = private)
        Residuals
        Response = 1
        Bins = "auto"
        Density = true
        AddNormalCurve = true
        ShowMetrics = true
        Color = "#4E79A7"
        Alpha = 0.6
        Mean
        Std
        Skewness
        Kurtosis
    end

    properties (Access = private)
        Values
        Multivariate = false
        IntegerInput = false
    end

    methods
        function obj = ResidualDistributionPlot(residuals,options)
            arguments
                residuals {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
                options.Response (1,1) {mustBeNumeric,mustBeReal,  mustBeFinite,mustBeInteger} = 1
                options.TargetIndex (1,1) {mustBeNumeric,mustBeReal,  mustBeFinite,mustBeInteger}   % deprecated alias of Response
                options.Bins = "auto"
                options.Density (1,1) {mustBeA(options.Density,'logical')} = true
                options.AddNormalCurve (1,1) {mustBeA(options.AddNormalCurve,'logical')} = true
                options.ShowMetrics (1,1) {mustBeA(options.ShowMetrics,'logical')} = true
                options.AddStats (1,1) {mustBeA(options.AddStats,'logical')}   % deprecated alias of ShowMetrics
                options.Color = "#4E79A7"
                options.Alpha (1,1) {mustBeNumeric,mustBeReal,mustBeFinite, ...
                    mustBeGreaterThanOrEqual(options.Alpha,0), ...
                    mustBeLessThanOrEqual(options.Alpha,1)} = 0.6
            end
            options = patworks.internal.deprecatedOption(options, "TargetIndex", "Response", "patworks.plotting.ResidualDistributionPlot", 1);
            options = patworks.internal.deprecatedOption(options, "AddStats", "ShowMetrics", "patworks.plotting.ResidualDistributionPlot", true);
            if numel(residuals) < 3
                error('patworks:plotting:TooFewSamples', ...
                    'Need at least three residuals for a distribution plot.');
            end
            [obj.Values,obj.Multivariate] = ...
                patworks.plotting.internal.diagnosticTarget( ...
                residuals,options.Response);
            obj.Residuals = residuals;
            obj.IntegerInput = isinteger(residuals);
            fields = fieldnames(options);
            for index = 1:numel(fields)
                obj.(fields{index}) = options.(fields{index});
            end
            obj.Mean = mean(obj.Values);
            obj.Std = std(obj.Values,0);
            if numel(obj.Values) < 2
                obj.Std = NaN;
            end
            centered = obj.Values-obj.Mean;
            second = mean(centered.^2);
            if second <= (eps('double')*obj.Mean)^2
                obj.Skewness = NaN;
                obj.Kurtosis = NaN;
            else
                obj.Skewness = mean(centered.^3)/second^1.5;
                obj.Kurtosis = mean(centered.^4)/second^2-3;
            end
        end

        function data = getData(obj)
            %getData - Return histogram coordinates and distribution moments
            %   D = getData(OBJ) returns Edges and Counts column vectors.
            %   Counts are normalized densities when Density is true.
            %   NormalX and NormalY are 200-point columns when the normal
            %   overlay is enabled with density normalization, or empty.
            %   Mean, Std, Skewness, and Kurtosis contain scalar moments.
            %
            %   See also render, show
            [counts,edges] = patworks.plotting.internal.histogramCounts( ...
                obj.Values,obj.Bins,obj.Density,obj.IntegerInput);
            data = struct('Edges',edges,'Counts',counts, ...
                'NormalX',zeros(0,1),'NormalY',zeros(0,1), ...
                'Mean',obj.Mean,'Std',obj.Std, ...
                'Skewness',obj.Skewness,'Kurtosis',obj.Kurtosis);
            if obj.AddNormalCurve && obj.Density
                first = min(obj.Values);
                last = max(obj.Values);
                data.NormalX = (0:199).' * ((last-first)/199) + first;
                data.NormalX(end) = last;
                standardized = (data.NormalX-obj.Mean)/obj.Std;
                data.NormalY = exp(-0.5*standardized.^2)/(sqrt(2*pi)*obj.Std);
            end
        end
    end

    methods (Access = protected)
        function mode = axesMode(~)
            mode = "bar";
        end
        function labels = defaultLabels(obj)
            titleText = "Residual Distribution";
            if obj.Multivariate
                shownTarget = obj.Response;
                if shownTarget < 0   % counted from the last response
                    shownTarget = size(obj.Residuals,2)+shownTarget+1;
                end
                titleText = titleText+" (Target "+string(shownTarget)+")";
            end
            yText = "Count";
            if obj.Density
                yText = "Probability Density";
            end
            labels = struct('Title',titleText,'XLabel',"Residuals", ...
                'YLabel',yText);
        end

        function renderCore(obj,ax,options)
            S = patworks.plotting.Style;
            bins = patworks.plotting.internal.option(options,'Bins',obj.Bins);
            [counts,edges] = patworks.plotting.internal.histogramCounts( ...
                obj.Values,bins,obj.Density,obj.IntegerInput);
            xline(ax,0,':','Color',patworks.plotting.internal.colorRgb(S.ZeroLineColor), ...
                'LineWidth',1.1,'HandleVisibility','off');
            if ~isempty(counts)
                hHist = histogram(ax,'BinEdges',edges(:).','BinCounts',counts(:).', ...
                    'FaceColor',patworks.plotting.internal.colorRgb(obj.Color), ...
                    'FaceAlpha',obj.Alpha,'EdgeColor',[0.15 0.20 0.26], ...
                    'LineWidth',0.6,'DisplayName','Residuals');
                hHist.Annotation.LegendInformation.IconDisplayStyle = 'off';
            end
            if obj.AddNormalCurve && obj.Density && isfinite(obj.Std) && obj.Std > 0
                data = obj.getData();
                caption = sprintf('Normal (μ = %.3g, σ = %.3g)',obj.Mean,obj.Std);
                patworks.plotting.internal.lineData(ax,data.NormalX,data.NormalY, ...
                    struct('Color',S.DatasetColors.test,'LineWidth',2.0,'Alpha',0.9, ...
                    'Label',caption,'XTipLabel','Residual','YTipLabel','Normal Density'));
                patworks.plotting.internal.updateLegend(ax);
                if obj.ShowMetrics && ~isempty(ax.Legend)
                    ax.Legend.Location = 'northwest';
                end
            end
            if obj.ShowMetrics
                caption = sprintf(['n = %d\nMean: %.4g\nSD: %.4g\n' ...
                    'Skewness: %.3f\nKurtosis: %.3f'], ...
                    numel(obj.Values),obj.Mean,obj.Std,obj.Skewness,obj.Kurtosis);
                patworks.plotting.internal.metricsBox(ax,string(caption),Location="northeast");
            end
        end
    end

    properties (Dependent, Hidden, SetAccess = private)
        TargetIndex % deprecated: use Response
    end

    methods
        function value = get.TargetIndex(obj)
            value = obj.Response;
        end

        function obj = set.TargetIndex(obj, value)
            % Lets objects saved before the rename load their value.
            obj.Response = value;
        end
    end

    properties (Dependent, Hidden, SetAccess = private)
        AddStats % deprecated: use ShowMetrics
    end

    methods
        function value = get.AddStats(obj)
            value = obj.ShowMetrics;
        end

        function obj = set.AddStats(obj, value)
            % Lets objects saved before the rename load their value.
            obj.ShowMetrics = value;
        end
    end
end
