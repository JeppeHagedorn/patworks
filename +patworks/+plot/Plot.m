classdef Plot < handle
    %Plot - Standard result of every patworks.plot function
    %   H = patworks.plot.<name>(...) returns a Plot with:
    %       Figure   - figure that holds the plot
    %       Axes     - the axes drawn on
    %       Graphics - struct of named graphics handles (Lines, Points, ...)
    %       Data     - table of exactly what was drawn (one row per point or
    %                  line); use it to check or reuse the numbers
    %       Info     - struct of computed values (limits, metrics, ...)
    %
    %   Plot functions:
    %       save  - Export to PNG, PDF, SVG or JPG
    %       close - Close the figure (only if the plot created it)
    %
    %   Example:
    %       d = patworks.datasets.load("tablets");
    %       h = patworks.plot.spectra(d.role("calibration"), ColorBy="API");
    %       h.save(fullfile(tempdir, "spectra.png"));
    %       head(h.Data)
    %
    %   See also patworks.plot.spectra, patworks.plot.scores

    properties (SetAccess = immutable)
        Figure
        Axes
        Graphics (1,1) struct
        Data table
        Info (1,1) struct
    end

    properties (SetAccess = immutable, Hidden)
        OwnsFigure (1,1) logical = true
    end

    methods
        function obj = Plot(fig, ax, graphics, data, info, ownsFigure)
            arguments
                fig
                ax
                graphics (1,1) struct = struct()
                data table = table()
                info (1,1) struct = struct()
                ownsFigure (1,1) logical = true
            end
            obj.Figure = fig;
            obj.Axes = ax;
            obj.Graphics = graphics;
            obj.Data = data;
            obj.Info = info;
            obj.OwnsFigure = ownsFigure;
            % Draw a visible figure now. MATLAB otherwise renders it only
            % when the code pauses or ends, so in a long script (notably in
            % MATLAB Online) the windows stay empty while later steps run.
            if isscalar(fig) && isgraphics(fig, 'figure') && string(fig.Visible) == "on"
                drawnow;
            end
        end

        function save(obj, file, options)
            %save - Export the plot (whole figure, or just its axes in a layout)
            %   save(H,FILE) writes PNG/JPG at 300 dpi or vector PDF/SVG,
            %   chosen by the extension of FILE.
            %   save(H,FILE,Resolution=R) sets the raster resolution.
            arguments
                obj (1,1) patworks.plot.Plot
                file (1,1) string
                options.Resolution (1,1) double {mustBePositive} = 300
            end
            [~, ~, extension] = fileparts(file);
            target = obj.Figure;
            if ~obj.OwnsFigure
                target = obj.Axes;
            end
            if any(lower(extension) == [".pdf", ".svg", ".eps"])
                exportgraphics(target, file, ContentType="vector");
            else
                exportgraphics(target, file, Resolution=options.Resolution);
            end
        end

        function close(obj)
            %close - Close the figure if this plot created it
            if obj.OwnsFigure && isgraphics(obj.Figure)
                close(obj.Figure);
            end
        end
    end
end
