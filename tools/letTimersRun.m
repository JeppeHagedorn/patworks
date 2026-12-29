function letTimersRun(fig, seconds)
    %letTimersRun - Wait as a window waits for its user, so that its timers work
    %   letTimersRun(FIG, SECONDS) waits SECONDS in a uiwait on the figure
    %   FIG. The timers of the app windows draw only while no code runs or
    %   a uiwait waits (patworks.app.internal.isResting), so a script or a
    %   test that wants to see what they do waits here, not in pause. It
    %   returns earlier when FIG closes.
    %
    %   See also uiwait, uiresume, renderAppGallery
    arguments
        fig (1,1) matlab.ui.Figure
        seconds (1,1) double {mustBePositive}
    end
    % It fires again and again: once, before uiwait has begun, would be lost.
    wake = timer('ExecutionMode', 'fixedSpacing', 'StartDelay', round(seconds, 3), 'Period', 0.1, ...
        'TimerFcn', @(~, ~) resume(fig));
    cleanup = onCleanup(@() discard(wake));
    start(wake);
    uiwait(fig);
end

function resume(fig)
    if isvalid(fig)
        uiresume(fig);
    end
end

function discard(wake)
    stop(wake);
    delete(wake);
end
