classdef YResidualsPlot < patworks.plotting.BasePlot
    %YResidualsPlot - Draw residuals against sample number or another variable
    %   Lower-level drawing class used by the inspectors; for a standard
    %   figure use patworks.plot.residuals. OBJ = patworks.plotting.
    %   YResidualsPlot(R) draws the residuals R against zero-based sample
    %   numbers, with a zero line.
    %
    %   Options:
    %       XValues           - values for the horizontal axis instead
    %       Response          - response column when R is a matrix (default 1)
    %       AddZeroLine       - draw the zero line (default true)
    %       AddConfidenceBand - [] or false (default, none); true draws +/- 2
    %                           population SD, a number K draws +/- K SD
    %       ColorBy, ColorMode, Colormap, ColorbarLabel ("Value") - coloring
    %       Annotations       - text written next to each point
    %       Label ("Residuals"), Color ("#4E79A7") - legend entry and color
    %
    %   Properties:
    %       Residuals, XValues, Response and the options above
    %
    %   Notes:
    %       TargetIndex= (option and property) is a deprecated alias of Response.
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration"); test = d.role("test");
    %       model = fit(patworks.regression.PLS(NumComponents=4), cal.X, cal.Y);
    %       r = predict(model, test.X) - test.Y;
    %       v = patworks.plotting.YResidualsPlot(r, XValues=test.Y, AddConfidenceBand=true);
    %       v.show(Visible="off");
    %
    %   See also patworks.plot.residuals, ResidualDistributionPlot, QQPlot
    properties (SetAccess=private)
        Residuals
        XValues = []
        Response = 1
        ColorBy = []
        Annotations = []
        Label = "Residuals"
        Color = "#4E79A7"
        Colormap = []
        AddZeroLine = true
        AddConfidenceBand = []
        ColorMode = []
        ColorbarLabel = "Value"
    end
    properties (Access=private)
        Values
        Axis
        Multivariate = false
    end
    methods
        function obj = YResidualsPlot(residuals,options)
            arguments
                residuals {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
                options.XValues {mustBeNumeric,mustBeReal,mustBeFinite} = []
                options.Response (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 1
                options.TargetIndex (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive}   % deprecated alias of Response
                options.ColorBy = []
                options.Annotations = []
                options.Label {mustBeTextScalar} = "Residuals"
                options.Color = "#4E79A7"
                options.Colormap = []
                options.AddZeroLine (1,1) {mustBeA(options.AddZeroLine,'logical')} = true
                options.AddConfidenceBand = []
                options.ColorMode = []
                options.ColorbarLabel {mustBeTextScalar} = "Value"
            end
            options = patworks.internal.deprecatedOption(options, "TargetIndex", "Response", "patworks.plotting.YResidualsPlot", 1);
            [obj.Values,obj.Multivariate] = patworks.plotting.internal.diagnosticTarget(residuals,options.Response);
            obj.Residuals = residuals;
            names = fieldnames(options);
            for k=1:numel(names)
                obj.(names{k}) = options.(names{k});
            end
            patworks.plotting.internal.coloring( ...
                obj.ColorBy,numel(obj.Values),obj.ColorMode,obj.Colormap);
            if isempty(obj.XValues)
                obj.Axis = (1:numel(obj.Values)).';
            elseif ~isvector(obj.XValues) || numel(obj.XValues)~=numel(obj.Values)
                error('patworks:plotting:ShapeMismatch','XValues must align with residual samples.');
            else
                obj.Axis = obj.XValues(:);
            end
        end
        function data = getData(obj)
            data = struct('X',obj.Axis,'Y',obj.Values,'BandLower',[],'BandUpper',[],'NStd',[]);
            % false hides the band like []; up to 0.18 false drew it.
            if ~isempty(obj.AddConfidenceBand) && ~isequal(obj.AddConfidenceBand, false)
                multiple = obj.AddConfidenceBand;
                if islogical(multiple)
                    multiple = 2;
                end
                limit = double(multiple)*std(obj.Values,1);
                data.BandLower = -limit;
                data.BandUpper = limit;
                data.NStd = multiple;
            end
        end
    end
    methods (Access=protected)
        function mode = axesMode(~)
            mode = "scatter";
        end
        function labels = defaultLabels(obj)
            text = "Residuals Plot";
            if obj.Multivariate
                text = text+" - Target "+string(obj.Response);
            end
            xText = "X Values";
            if isempty(obj.XValues)
                xText = "Sample Index";
            end
            labels = struct('Title',text,'XLabel',xText,'YLabel',"Residuals");
        end
        function renderCore(obj,ax,options)
            S = patworks.plotting.Style;
            data = obj.getData();
            hadLegend = ~isempty(ax.Legend) && isgraphics(ax.Legend);
            threshRgb = patworks.plotting.internal.colorRgb(S.ThresholdColor);
            if ~isempty(data.BandLower)
                yregion(ax,data.BandLower,data.BandUpper, ...
                    'FaceColor',threshRgb,'FaceAlpha',0.08,'EdgeColor','none', ...
                    'HandleVisibility','off');
                yline(ax,data.BandUpper,'--','Color',threshRgb,'LineWidth',1.4, ...
                    'DisplayName',sprintf('±%.1fσ',data.NStd));
                yline(ax,data.BandLower,'--','Color',threshRgb,'LineWidth',1.4,'HandleVisibility','off');
            end
            if obj.AddZeroLine
                yline(ax,0,'-','Color',patworks.plotting.internal.colorRgb(S.ZeroLineColor), ...
                    'LineWidth',1.2,'HandleVisibility','off');
            end
            settings = options;
            fields = {'ColorBy','ColorMode','Colormap','ColorbarLabel','Color','Label'};
            for k=1:numel(fields)
                if ~isfield(settings,fields{k})
                    settings.(fields{k}) = obj.(fields{k});
                end
            end
            settings.XTipLabel = 'X';
            settings.YTipLabel = 'Residual';
            settings.Alpha = patworks.plotting.internal.option(options,'Alpha',0.72);
            settings.SizeData = patworks.plotting.internal.option(options,'SizeData',S.MarkerSize);
            settings.EdgeColor = patworks.plotting.internal.option(options,'EdgeColor','white');
            settings.LineWidth = patworks.plotting.internal.option(options,'LineWidth',0.6);
            patworks.plotting.internal.scatterData(ax,data.X,data.Y,settings);
            if ~isempty(obj.Annotations)
                patworks.plotting.annotatePoints(ax,data.X,data.Y,obj.Annotations);
            end
            coloring = patworks.plotting.internal.coloring( ...
                obj.ColorBy,numel(obj.Values),obj.ColorMode,obj.Colormap);
            if coloring.IsCategorical || strlength(string(settings.Label)) > 0
                patworks.plotting.internal.updateLegend(ax);
            elseif ~hadLegend
                legend(ax,'off');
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
end
