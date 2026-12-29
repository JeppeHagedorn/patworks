function tf = isDrawing()
%isDrawing - Whether MATLAB is taking a picture or making a legend right now
%   TF = patworks.app.internal.isDrawing(), called by the callback of a
%   timer, is true when the timer fired inside exportapp, exportgraphics,
%   copygraphics, getframe, print or saveas, or inside legend or colorbar:
%   MATLAB runs timers while it waits in these functions, and their names
%   are then on the call stack, whichever window the function works on.
%
%   A picture taken then could show a half-changed window, and MATLAB does
%   not expect other graphics to change inside legend. So every timer of a
%   window asks this first, and starts again a little later while it is
%   true. It does not see a drawnow, which is not on the call stack: what
%   keeps a timer from stopping MATLAB there is that its callback only sets
%   properties (see AppWindow).
%
%   See also patworks.app.internal.AppWindow, dbstack

    calls = dbstack;
    tf = any(ismember({calls.name}, {'exportapp', 'exportgraphics', 'copygraphics', ...
        'getframe', 'print', 'saveas', 'legend', 'colorbar'}));
end
