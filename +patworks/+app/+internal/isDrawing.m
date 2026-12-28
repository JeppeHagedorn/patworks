function tf = isDrawing()
%isDrawing - Whether MATLAB is taking a picture or making a legend right now
%   TF = patworks.app.internal.isDrawing(), called by the callback of a
%   timer, is true when the timer fired inside exportapp, exportgraphics,
%   copygraphics, getframe, print or saveas, or inside legend or colorbar:
%   MATLAB runs timers while it waits in these functions, and their names
%   are then on the call stack, whichever window the function works on.
%
%   A timer that changes graphics during a picture can stop MATLAB for good
%   (R2026b on Linux: 18 of 929 first exports of a new window, with and
%   without a drawnow in the callback; none of 614 when the callback did
%   nothing until the export was over). During legend, reading the position
%   of another legend gave the error "Matrix dimensions must agree" inside
%   MATLAB. So every timer of a window asks this first, and starts again a
%   little later while it is true.
%
%   See also patworks.app.internal.AppWindow, dbstack

    calls = dbstack;
    tf = any(ismember({calls.name}, {'exportapp', 'exportgraphics', 'copygraphics', ...
        'getframe', 'print', 'saveas', 'legend', 'colorbar'}));
end
