function tf = isDrawing()
%isDrawing - Whether a timer interrupted code that is known to draw
%   TF = patworks.app.internal.isDrawing(), called by the callback of a
%   timer, is true when the timer interrupted code of PATworks (this
%   window or another one) or one of the functions exportapp,
%   exportgraphics, copygraphics, getframe, print, saveas, legend and
%   colorbar, whoever called it. The timer then starts again a little
%   later: what it does could disturb the drawing.
%
%   It does not see a drawnow in other code, which is not on the call
%   stack. That is enough for a callback that makes MATLAB draw nothing
%   itself, such as nativeNavigation. One that draws, or that reads a
%   position or a name of a plot, asks patworks.app.internal.isResting.
%
%   See also patworks.app.internal.isResting,
%       patworks.app.internal.AppWindow, dbstack

    calls = patworks.app.internal.interruptedCalls();
    package = fileparts(fileparts(fileparts(mfilename('fullpath'))));
    tf = any(startsWith({calls.file}, [package, filesep])) || any(ismember({calls.name}, ...
        {'exportapp', 'exportgraphics', 'copygraphics', 'getframe', 'print', 'saveas', ...
        'legend', 'colorbar'}));
end
