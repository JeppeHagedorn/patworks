function exportAppRetrying(fig, file, options)
    %exportAppRetrying - exportapp, retried at most twice when the export itself fails
    %   exportAppRetrying(FIG, FILE) calls exportapp(FIG, FILE). When that
    %   throws MATLAB:ui:figure:ExportUnsuccessful (intermittent on the
    %   Windows CI runner), it prints a line saying so, calls drawnow,
    %   pauses 0.5 s and exports again, at most 2 times; the error of the
    %   last attempt is then rethrown. Any other error is rethrown at once.
    %   Only the export is retried: what callers do with the captured
    %   image (comparisons, layout checks) is unchanged.
    %
    %   Options (for tracing and tests; the defaults change nothing):
    %       AttemptLog - CSV file to which every attempt appends a row
    %                    Frame,Attempt,Seconds,Status (Status is "ok" or
    %                    the error identifier); default "": no log. A log
    %                    that cannot be written warns
    %                    (patworks:tools:TraceWrite) and changes nothing
    %                    else: the retries and the error rethrown are the
    %                    same as without a log.
    %       ExportFcn  - function called as EXPORTFCN(FIG, FILE) in place
    %                    of exportapp (default @exportapp)
    %
    %   See also probeAppLayout, renderAppGallery, exportapp
    arguments
        fig
        file
        options.AttemptLog (1,1) string = ""
        options.ExportFcn (1,1) function_handle = @exportapp
    end
    retries = 2;
    logging = options.AttemptLog ~= "";
    for attempt = 0:retries
        if logging
            started = tic;
        end
        try
            options.ExportFcn(fig, file);
        catch problem
            if logging
                record(options.AttemptLog, file, attempt, toc(started), string(problem.identifier));
            end
            if ~strcmp(problem.identifier, 'MATLAB:ui:figure:ExportUnsuccessful') || attempt == retries
                rethrow(problem);
            end
            [~, name, extension] = fileparts(file);
            fprintf('exportAppRetrying: exportapp of %s%s failed (%s: %s); retry %d of %d.\n', ...
                name, extension, problem.identifier, problem.message, attempt + 1, retries);
            drawnow;
            pause(0.5);
            continue
        end
        if logging
            record(options.AttemptLog, file, attempt, toc(started), "ok");
        end
        return
    end
end

function record(logFile, file, attempt, elapsed, status)
    % One CSV row per attempt; the header is written with the first row.
    % The log is diagnostic only: a log that cannot be written gives a
    % warning, so the export's own error and the retries are unchanged.
    header = ~isfile(logFile);
    descriptor = fopen(logFile, 'a');
    if descriptor < 0
        warning('patworks:tools:TraceWrite', 'Cannot append to the attempt log %s.', logFile);
        return
    end
    closeLog = onCleanup(@() fclose(descriptor));
    if header
        fprintf(descriptor, 'Frame,Attempt,Seconds,Status\n');
    end
    [~, frame] = fileparts(file);
    fprintf(descriptor, '%s,%d,%.6f,%s\n', frame, attempt + 1, elapsed, status);
    clear closeLog
end
