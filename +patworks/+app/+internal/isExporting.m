function tf = isExporting()
%isExporting - Whether MATLAB is taking a picture of a window right now
%   TF = patworks.app.internal.isExporting(), called by the callback of a
%   timer, is true when the timer fired inside exportapp, exportgraphics,
%   copygraphics, getframe, print or saveas: MATLAB runs timers while it
%   waits for the picture, and their names are then on the call stack.
%
%   A timer that changes graphics at that moment can stop MATLAB for good
%   (R2026b on Linux: 18 of 929 first exports of a new window, with and
%   without a drawnow in the callback; none of 614 when the callback did
%   nothing until the export was over). So every timer of a window asks
%   this first, and starts again a little later while it is true.
%
%   See also patworks.app.internal.AppWindow, dbstack

    calls = dbstack;
    tf = any(ismember({calls.name}, {'exportapp', 'exportgraphics', 'copygraphics', ...
        'getframe', 'print', 'saveas'}));
end
