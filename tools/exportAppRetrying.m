function exportAppRetrying(fig, file)
    %exportAppRetrying - exportapp, retried at most twice when the export itself fails
    %   exportAppRetrying(FIG, FILE) calls exportapp(FIG, FILE). When that
    %   throws MATLAB:ui:figure:ExportUnsuccessful (intermittent on the
    %   Windows CI runner), it prints a line saying so, calls drawnow,
    %   pauses 0.5 s and exports again, at most 2 times; the error of the
    %   last attempt is then rethrown. Any other error is rethrown at once.
    %   Only the export is retried: what callers do with the captured
    %   image (comparisons, layout checks) is unchanged.
    %
    %   See also probeAppLayout, renderAppGallery, exportapp
    retries = 2;
    for attempt = 0:retries
        try
            exportapp(fig, file);
            return
        catch problem
            if ~strcmp(problem.identifier, 'MATLAB:ui:figure:ExportUnsuccessful') || attempt == retries
                rethrow(problem);
            end
            [~, name, extension] = fileparts(file);
            fprintf('exportAppRetrying: exportapp of %s%s failed (%s: %s); retry %d of %d.\n', ...
                name, extension, problem.identifier, problem.message, attempt + 1, retries);
            drawnow;
            pause(0.5);
        end
    end
end
