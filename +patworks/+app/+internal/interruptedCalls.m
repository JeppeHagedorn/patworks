function calls = interruptedCalls()
%interruptedCalls - What a timer interrupted
%   CALLS = patworks.app.internal.interruptedCalls(), called by the
%   callback of a timer, returns the call stack below the timer (a struct
%   array as from dbstack, with complete file names). It is empty when no
%   code runs, and when the code that runs waits for the user in a uiwait.
%   Outside the callback of a timer it is empty as well.
%
%   See also patworks.app.internal.isDrawing,
%       patworks.app.internal.isResting, dbstack

    calls = dbstack('-completenames');
    first = find(strcmp({calls.name}, 'timercb'), 1);
    if isempty(first)
        first = numel(calls);
    end
    calls = calls(first+1:end);
    waiting = find(strcmp({calls.name}, 'uiwait'), 1);
    if ~isempty(waiting)
        calls = calls(1:waiting-1);      % what runs while uiwait waits
    end
end
