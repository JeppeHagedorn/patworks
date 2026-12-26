classdef DistancesPlot < patworks.plotting.BasePlot
    %DistancesPlot - Draw a distance per sample, or one distance against another
    %   Lower-level drawing class used by the inspectors; for a standard
    %   figure use patworks.plot.distances or patworks.plot.outlierMap.
    %   OBJ = patworks.plotting.DistancesPlot(D) draws the values D against
    %   sample number 1..N; DistancesPlot(D, X=E) draws D against E, for
    %   example Q residuals against Hotelling's T².
    %
    %   Options:
    %       X               - values for the horizontal axis (default 1..N)
    %       ConfidenceLines - [XLIMIT YLIMIT] limit lines (NaN skips one)
    %       ColorBy, ColorMode, Colormap, ColorbarLabel ('Value') - coloring
    %       SampleIDs       - names shown in data tips
    %       Annotations     - text written next to each point
    %       Label ('Data'), Color, Marker - legend entry and markers (default
    %                         marker 'o'; from the eleventh category on the
    %                         default markers differ, see Style.CycleMarkers)
    %
    %   Example:
    %       t2 = [1.2 0.8 3.5 0.6 1.1 2.0]; q = [0.4 0.5 2.1 0.3 0.6 0.9];
    %       v = patworks.plotting.DistancesPlot(q, X=t2, ConfidenceLines=[3 1.5], SampleIDs="S" + (1:6));
    %       v.show(Visible="off", XLabel="Hotelling T²", YLabel="Q");
    %
    %   See also patworks.plot.distances, patworks.plot.outlierMap, ScoresPlot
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
        MarkerGiven = false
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
                options.Marker {mustBeTextScalar} = ""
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
            obj.MarkerGiven = strlength(string(options.Marker)) > 0;
            obj.Marker = 'o';
            if obj.MarkerGiven
                obj.Marker = options.Marker;
            end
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
            if obj.MarkerGiven
                defaults.Marker = obj.Marker;
            end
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
            % One line per limit when several cohorts share the axes.
            if ~isnan(obj.ConfidenceLines(1)) && ...
                    ~isDrawn(ax,'PATworksDistanceXLimit',obj.ConfidenceLines(1))
                xline(ax,obj.ConfidenceLines(1),'--','Color',threshRgb, ...
                    'LineWidth',1.4,'Alpha',0.85,'HandleVisibility','off', ...
                    'Tag','PATworksDistanceXLimit');
            end
            if ~isnan(obj.ConfidenceLines(2)) && ...
                    ~isDrawn(ax,'PATworksDistanceYLimit',obj.ConfidenceLines(2))
                yline(ax,obj.ConfidenceLines(2),'--','Color',threshRgb, ...
                    'LineWidth',1.4,'Alpha',0.85,'HandleVisibility','off', ...
                    'Tag','PATworksDistanceYLimit');
            end
            patworks.plotting.internal.includeInLimits(ax, ...
                [findall(ax,'Tag','PATworksDistanceXLimit'); ...
                findall(ax,'Tag','PATworksDistanceYLimit')]);
            if ~isempty(obj.Annotations)
                patworks.plotting.annotatePoints(ax,obj.X,obj.Y,obj.Annotations, ...
                    FontSize=S.AnnotationFontSize-1,Offset=[5 5]);
            end
        end
    end
end

function tf = isDrawn(ax,tag,value)
    % The limit lines are out of findobj's sight (HandleVisibility "off").
    lines = findall(ax,'Tag',tag);
    tf = false;
    for k = 1:numel(lines)
        tf = tf || isequal(lines(k).Value,value);
    end
end
