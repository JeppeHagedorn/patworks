function tf = isDrawing()
%isDrawing - Whether a timer interrupted code that may be drawing
%   TF = patworks.app.internal.isDrawing(), called by the callback of a
%   timer, tells whether the timer has to wait. MATLAB runs timers in the
%   middle of other code, also inside a drawnow. A callback that changes
%   graphics there, or only asks for a position, can stop MATLAB for good:
%   the layout then waits for a lock that the interrupted drawnow holds
%   (R2026b on Linux). So every timer of a window asks this first, and
%   starts again a little later while it is true.
%
%   A drawnow is not on the call stack, so what the timer interrupted
%   decides. TF is
%     true  - in code of PATworks (this window or another one), and in
%             exportapp, exportgraphics, copygraphics, getframe, print,
%             saveas, legend and colorbar, whoever called them;
%     true  - in other code (a script, a test), until that code has been
%             at the same line for 0.15 s: at a pause or an input, not in
%             a short drawnow. A script that draws again and again at one
%             line is not told apart from one that pauses there;
%     false - when no code runs, or a uiwait waits for the user.
%
%   See also patworks.app.internal.AppWindow, dbstack

    persistent place arrived seen
    calls = dbstack('-completenames');
    first = find(strcmp({calls.name}, 'timercb'), 1);
    if isempty(first)
        first = numel(calls);        % not called by a timer: nothing to wait for
    end
    calls = calls(first+1:end);      % what the timer interrupted
    waiting = find(strcmp({calls.name}, 'uiwait'), 1);
    if ~isempty(waiting)
        calls = calls(1:waiting-1);  % what runs while uiwait waits
    end
    if isempty(calls)
        tf = false;
        return
    end
    package = fileparts(fileparts(fileparts(mfilename('fullpath'))));
    tf = any(startsWith({calls.file}, [package, filesep])) || any(ismember({calls.name}, ...
        {'exportapp', 'exportgraphics', 'copygraphics', 'getframe', 'print', 'saveas', ...
        'legend', 'colorbar'}));
    if tf
        patworks.app.internal.tracePoint('waits: app or export');
        return
    end
    if strcmp(getenv('PATWORKS_PROBE_FIX'), 'app'), patworks.app.internal.tracePoint('no line rule'); return, end
    here = strjoin(string({calls.file}) + ":" + string([calls.line]), newline);
    if isempty(place) || here ~= place || toc(seen) > 1
        place = here;
        arrived = tic;
    end
    seen = tic;
    tf = toc(arrived) < 0.15;
    patworks.app.internal.tracePoint(sprintf('other code, waits %d', tf));
end
