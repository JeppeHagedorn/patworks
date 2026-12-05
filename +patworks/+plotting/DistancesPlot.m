classdef DistancesPlot < patworks.plotting.BasePlot
    %DistancesPlot - Plot distances against 1-based samples or paired diagnostics
    %   OBJ = DistancesPlot(Y) uses one-based sample coordinates 1 through N.
    %   OBJ = DistancesPlot(Y,X=X) displays paired diagnostic coordinates
    %   (e.g., Q residuals versus Hotelling's T²).
    %
    %   ColorBy, ColorMode, Colormap, ColorbarLabel, SampleIDs, Annotations,
    %   Color, Label="Data", and Marker="o" control sample presentation.
    %   ConfidenceLines=[XLIMIT YLIMIT] adds zoom-persistent vertical and
    %   horizontal tab10-red threshold lines. NaN omits a limit.
    %
    %   See also ScoresPlot, YResidualsPlot
    properties (SetAccess=private)
        X
        Y
        SampleIDs = []
        ColorBy
        Annotations
        Label
        Color
        Colormap
        Marker
        ConfidenceLines
        ColorMode
        ColorbarLabel
        IsCategorical
    end
    properties (Access=private)
        HasExplicitX
    end
    methods
        function obj = DistancesPlot(y,options)
            arguments
                y {mustBeNumeric,mustBeReal,mustBeFinite,mustBeVector,mustBeNonempty}
                options.X {mustBeNumeric,mustBeReal,mustBeFinite} = []
                options.SampleIDs = []
                options.ColorBy = []
                options.Annotations = []
                options.Label {mustBeTextScalar} = 'Data'
                options.Color = []
                options.Colormap = []
                options.Marker {mustBeTextScalar} = 'o'
                options.ConfidenceLines = []
                options.ColorMode = []
                options.ColorbarLabel {mustBeTextScalar} = 'Value'
            end
            obj.Y = double(y(:));
            obj.HasExplicitX = ~isempty(options.X);
            obj.X = (1:numel(y)).';
            if obj.HasExplicitX
                if ~isvector(options.X) || numel(options.X)~=numel(y)
                    error('patworks:plotting:InvalidDimensions','X and Y must have the same length.');
                end
                obj.X = double(options.X(:));
            end
            obj.SampleIDs = options.SampleIDs;
            obj.ColorBy = options.ColorBy;
            obj.Annotations = options.Annotations;
            obj.Label = options.Label;
            obj.Color = options.Color;
            obj.Marker = options.Marker;
            obj.ColorMode = options.ColorMode;
            obj.ColorbarLabel = options.ColorbarLabel;
            info = patworks.plotting.internal.coloring(options.ColorBy, ...
                numel(y),options.ColorMode,options.Colormap);
            obj.Colormap = info.Colormap;
            obj.IsCategorical = info.IsCategorical;
            obj.ConfidenceLines = [NaN NaN];
            if isnumeric(options.ConfidenceLines) && ~isempty(options.ConfidenceLines)
                if numel(options.ConfidenceLines)~=2
                    error('patworks:plotting:InvalidConfidence','Use [XLimit YLimit] with NaN for missing limits.');
                end
                obj.ConfidenceLines = reshape(double(options.ConfidenceLines),1,[]);
            end
            if ~isempty(options.Annotations) && numel(options.Annotations)~=numel(y)
                error('patworks:plotting:InvalidDimensions','Annotations must match Y.');
            end
        end
        function data = getData(obj)
            data = struct('X',obj.X,'Y',obj.Y,'ConfidenceLines',obj.ConfidenceLines);
        end
    end
    methods (Access=protected)
        function mode = axesMode(~)
            mode = "scatter";
        end
        function labels = defaultLabels(obj)
            xLabel = 'Sample Index';
            if obj.HasExplicitX
                xLabel = 'X';
            end
            labels = struct('Title','Diagnostic Distances','XLabel',xLabel,'YLabel','Distance');
        end
        function renderCore(obj,ax,options)
            S = patworks.plotting.Style;
            defaults = struct;
            defaults.ColorBy = obj.ColorBy;
            defaults.ColorMode = obj.ColorMode;
            defaults.Colormap = obj.Colormap;
            defaults.ColorbarLabel = obj.ColorbarLabel;
            defaults.Color = obj.Color;
            defaults.Label = obj.Label;
            defaults.Marker = obj.Marker;
            defaults.SampleIDs = obj.SampleIDs;
            tipRows = cell(0,2);
            if isfinite(obj.ConfidenceLines(1)) && obj.ConfidenceLines(1) > 0
                tipRows(end+1,:) = {'X / Limit',obj.X ./ obj.ConfidenceLines(1)};
            end
            if isfinite(obj.ConfidenceLines(2)) && obj.ConfidenceLines(2) > 0
                tipRows(end+1,:) = {'Y / Limit',obj.Y ./ obj.ConfidenceLines(2)};
            end
            defaults.DataTipRows = tipRows;
            fields = fieldnames(options);
            for index = 1:numel(fields)
                defaults.(fields{index}) = options.(fields{index});
            end
            patworks.plotting.internal.scatterData(ax,obj.X,obj.Y,defaults);
            threshRgb = patworks.plotting.internal.colorRgb(S.ThresholdColor);
            if ~isnan(obj.ConfidenceLines(1)) && isempty(findobj(ax,'Tag','PATworksDistanceXLimit'))
                xline(ax,obj.ConfidenceLines(1),'--','Color',threshRgb, ...
                    'LineWidth',1.4,'Alpha',0.85,'HandleVisibility','off', ...
                    'Tag','PATworksDistanceXLimit');
            end
            if ~isnan(obj.ConfidenceLines(2)) && isempty(findobj(ax,'Tag','PATworksDistanceYLimit'))
                yline(ax,obj.ConfidenceLines(2),'--','Color',threshRgb, ...
                    'LineWidth',1.4,'Alpha',0.85,'HandleVisibility','off', ...
                    'Tag','PATworksDistanceYLimit');
            end
            if ~isempty(obj.Annotations)
                patworks.plotting.annotatePoints(ax,obj.X,obj.Y,obj.Annotations, ...
                    FontSize=S.AnnotationFontSize-1,Offset=[5 5]);
            end
        end
    end
end
