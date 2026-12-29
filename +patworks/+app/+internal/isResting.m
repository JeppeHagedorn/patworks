function tf = isResting(drawn)
%isResting - Whether a timer may draw now: no code runs, nothing was just drawn
%   TF = patworks.app.internal.isResting(), called by the callback of a
%   timer, is true when the timer interrupted no code (or only a uiwait)
%   and PATworks drew nothing in the last half second.
%
%   patworks.app.internal.isResting("drawn") records that a window has
%   just drawn or changed its plots, which MATLAB may still be rendering.
%
%   Why: MATLAB runs timers in the middle of other code, also inside a
%   drawnow that measures text. A callback that makes MATLAB lay out a
%   plot there stops MATLAB for good, because the layout waits for a lock
%   the interrupted drawnow holds (R2026b on Linux). Setting a property
%   does not lay out, but reading one often does: a position, a
%   DisplayName, automatic limits. The functions legend and colorbar read
%   such properties. A drawnow is not on the call stack, so any code that
%   runs counts: a script that pauses holds the timers until it ends.
%
%   Functions of MATLAB itself count for two seconds only, in case a
%   MATLAB desktop always has some on the stack.
%
%   See also patworks.app.internal.isDrawing,
%       patworks.app.internal.interruptedCalls

    persistent lastDrawn onlyMATLAB
    if nargin > 0 && drawn == "drawn"
        lastDrawn = tic;
        return
    end
    calls = patworks.app.internal.interruptedCalls();
    if isempty(calls)
        onlyMATLAB = [];
        tf = true;
    elseif all(startsWith({calls.file}, matlabroot)) && ~patworks.app.internal.isDrawing()
        if isempty(onlyMATLAB)
            onlyMATLAB = tic;
        end
        tf = toc(onlyMATLAB) > 2;
    else
        onlyMATLAB = [];
        tf = false;
    end
    tf = tf && (isempty(lastDrawn) || toc(lastDrawn) >= 0.5);
end
