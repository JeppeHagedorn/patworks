function [settled, settleMs, exportMs] = exportSettled(fig, file, resolution, options)
    %exportSettled - exportgraphics, repeated until the picture stops changing
    %   SETTLED = exportSettled(FIG, FILE, RESOLUTION) exports the figure
    %   FIG to the PNG FILE every 0.2 s until three exports in a row show
    %   the same pixels and 1.5 s have passed; the last one is kept. An
    %   invisible figure lays out asynchronously: its first export can show
    %   legend boxes and margins measured before the fonts were known.
    %   After 6 s and at least five exports it gives up and returns false.
    %
    %   [SETTLED, SETTLEMS, EXPORTMS] = exportSettled(...) also returns the
    %   time after which the picture no longer changed (NaN when it did not
    %   settle) and the duration of the last export, in milliseconds.
    %
    %   Options (for tests):
    %       ExportFcn  - function called as EXPORTFCN(FIG, FILE, RESOLUTION)
    %                    in place of exportgraphics
    %       MaxSeconds - give up after this time (default 6)
    %
    %   See also renderPlotGallery, renderAppGallery, layoutVerdict
    arguments
        fig
        file (1,1) string
        resolution (1,1) double {mustBePositive}
        options.ExportFcn (1,1) function_handle = @exportFigure
        options.MaxSeconds (1,1) double {mustBePositive} = 6
    end
    drawnow;
    pause(0.3);
    started = tic;
    [previous, exportMs] = exportOnce(fig, file, resolution, options.ExportFcn);
    changes = zeros(1, 0);
    seconds = zeros(1, 0);
    verdict = "waiting";
    while verdict == "waiting"
        pause(0.2);
        [image, exportMs] = exportOnce(fig, file, resolution, options.ExportFcn);
        changes(end+1) = ~isequal(image, previous); %#ok<AGROW>
        seconds(end+1) = toc(started); %#ok<AGROW>
        previous = image;
        [verdict, ~, lastChange] = layoutVerdict(changes, seconds, Tolerance=0, Matches=2, ...
            Quiet=0, MinSeconds=1.5, GiveUp=[options.MaxSeconds 4], MaxSeconds=5 * options.MaxSeconds);
    end
    settled = verdict == "stable";
    settleMs = NaN;
    if settled
        settleMs = 1000 * lastChange;
    end
end

function [image, exportMs] = exportOnce(fig, file, resolution, exportFcn)
    drawnow;
    exported = tic;
    exportFcn(fig, file, resolution);
    exportMs = 1000 * toc(exported);
    image = imread(file);
end

function exportFigure(fig, file, resolution)
    exportgraphics(fig, file, Resolution=resolution);
end
