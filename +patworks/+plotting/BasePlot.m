classdef (Abstract) BasePlot < patworks.plotting.Display
    %BasePlot - Base class of the older plot classes (figure, axes and options)
    %   Lower-level base class used by the plotting classes and the inspectors;
    %   for a standard figure use the patworks.plot functions. Subclasses
    %   (SpectraPlot, ScoresPlot, ...) implement renderCore; BasePlot supplies
    %   show and render. You do not create a BasePlot directly.
    %
    %   Methods:
    %       [FIG, AX] = show(OBJ, Name=Value)     - draw in a new figure
    %       [FIG, AX] = render(OBJ, AX, Name=Value) - draw on existing axes
    %                   (labels kept; repeated calls overlay)
    %       DATA = getData(OBJ)                   - the numbers drawn
    %
    %   Options (show and render):
    %       Visible   - "on" (default) or "off"
    %       FigSize   - [width height] in inches (FigureSize is an alias)
    %       Title, Subtitle, XLabel, YLabel, XLim, YLim
    %       Alpha, SizeData, EdgeColor, LineWidth, Color, Marker, LineStyle -
    %                   passed to the drawn lines and markers where supported
    %
    %   Example:
    %       v = patworks.plotting.ExplainedVariancePlot([0.62 0.21 0.09 0.04]);
    %       [fig, ax] = v.show(Visible="off", Title="Explained variance");
    %       close(fig);
    %
    %   See also Display, setupFigure, patworks.plot.Plot
    methods
        function [fig,ax] = show(obj,varargin)
            %show - Create a standalone plot figure
            %   [FIG,AX] = SHOW(OBJ,Visible="off") supports hidden exports.
            %
            %   See also render
            [ax,options] = parseInputs(varargin);
            if ~isfield(options,'FigSize') && ~isfield(options,'FigureSize')
                options.FigSize = obj.defaultFigureSize();
            end
            labels = obj.defaultShowLabels();
            if ~isfield(options,'XLabel') && isfield(labels,'XLabel')
                options.XLabel = labels.XLabel;
            end
            if ~isfield(options,'YLabel') && isfield(labels,'YLabel')
                options.YLabel = labels.YLabel;
            end
            if isempty(ax)
                args = namedargs2cell(options);
                [fig,ax] = obj.render(args{:});
            else
                args = namedargs2cell(options);
                [fig,ax] = obj.render(ax,args{:});
            end
            titleText = patworks.plotting.internal.option(options,'Title', ...
                patworks.plotting.internal.option(labels,'Title',""));
            if strlength(string(titleText))>0
                applyTitle(ax,titleText);
            end
        end

        function [fig,ax] = render(obj,varargin)
            %render - Draw on supplied axes or create a figure
            %   [FIG,AX] = render(OBJ,AX,Name=Value) overlays existing axes.
            %
            %   See also show
            [ax,options] = parseInputs(varargin);
            visible = patworks.plotting.internal.option(options,'Visible','on');
            dimensions = patworks.plotting.internal.option(options,'FigSize', ...
                patworks.plotting.internal.option(options,'FigureSize',obj.defaultFigureSize()));
            if isempty(ax)
                [fig,ax] = patworks.plotting.setupFigure( ...
                    FigSize=dimensions,Visible=visible,Mode=obj.axesMode());
            else
                if ~isscalar(ax) || ~isgraphics(ax,'axes')
                    error('patworks:plotting:InvalidAxes','Supply a scalar MATLAB axes handle.');
                end
                fig = ancestor(ax,'figure');
                if isfield(options,'Visible')
                    fig.Visible = visible;
                end
                patworks.plotting.internal.styleAxes(ax,Mode=obj.axesMode());
            end
            hold(ax,'on');
            obj.renderCore(ax,options);
            S = patworks.plotting.Style;
            labels = obj.defaultLabels();
            xText = patworks.plotting.internal.option(options,'XLabel', ...
                patworks.plotting.internal.option(labels,'XLabel',""));
            yText = patworks.plotting.internal.option(options,'YLabel', ...
                patworks.plotting.internal.option(labels,'YLabel',""));
            if isempty(ax.XLabel.String) && strlength(string(xText))>0
                xlabel(ax,xText,'FontName',S.FontName,'Interpreter','none');
            end
            if isempty(ax.YLabel.String) && strlength(string(yText))>0
                ylabel(ax,yText,'FontName',S.FontName,'Interpreter','none');
            end
            if isfield(options,'Title') && strlength(string(options.Title))>0
                applyTitle(ax,options.Title);
            end
            if isfield(options,'Subtitle') && strlength(string(options.Subtitle))>0
                subtitle(ax,options.Subtitle,'FontName',S.FontName,'Interpreter','none');
            end
            if isfield(options,'XLim') && ~isempty(options.XLim)
                xlim(ax,options.XLim);
            end
            if isfield(options,'YLim') && ~isempty(options.YLim)
                ylim(ax,options.YLim);
            end
        end

        function data = getData(~)
            %getData - Return the numerical quantities represented by a plot
            %   DATA = getData(OBJ) supports reproducible graphics checks.
            data = struct;
        end
    end
    methods (Access=protected)
        function labels = defaultShowLabels(obj)
            labels = obj.defaultLabels();
        end
        function labels = defaultLabels(~)
            labels = struct;
        end
        function dimensions = defaultFigureSize(~)
            dimensions = patworks.plotting.Style.DefaultFigSize;
        end
        function mode = axesMode(~)
            mode = "default";
        end
    end
    methods (Abstract, Access=protected)
        renderCore(obj,ax,options)
    end
end

function applyTitle(ax,titleText)
    S = patworks.plotting.Style;
    sz = S.TitleFontSize;
    if isa(ax.Parent,'matlab.graphics.layout.TiledChartLayout') && prod(double(ax.Parent.GridSize)) >= 4
        sz = S.TiledTitleFontSize;
    end
    title(ax,titleText,'FontName',S.FontName,'FontWeight','bold','FontSize',sz,'Interpreter','none');
end

function [ax,options] = parseInputs(inputs)
    ax = [];
    if ~isempty(inputs) && (isempty(inputs{1}) || ...
            (isscalar(inputs{1}) && isgraphics(inputs{1},'axes')))
        ax = inputs{1};
        inputs(1) = [];
    end
    if mod(numel(inputs),2)~=0
        error('patworks:plotting:InvalidOptions','Use name-value graphics options.');
    end
    options = struct;
    known = ["Visible","FigSize","FigureSize","Title","Subtitle","XLabel","YLabel", ...
        "XLim","YLim","Alpha","SizeData","EdgeColor","LineWidth", ...
        "Color","Marker","LineStyle","Label","MarkerSize","Bins", ...
        "BarOptions","LineOptions","ThresholdOptions","FaceColor", ...
        "FontSize","MarkerFaceColor","MarkerEdgeColor","ShowMetrics"];
    for index = 1:2:numel(inputs)
        name = string(inputs{index});
        if ~isscalar(name) || ~any(name==known)
            error('patworks:plotting:InvalidOptions','Unsupported native plot option: %s.',name);
        end
        options.(name) = inputs{index+1};
    end
end
