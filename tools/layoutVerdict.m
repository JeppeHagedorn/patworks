function [verdict, matches, lastChange] = layoutVerdict(changes, seconds, options)
    %layoutVerdict - Has a repeatedly captured layout settled?
    %   VERDICT = layoutVerdict(CHANGES, SECONDS) judges a series of
    %   captures of one window or figure. CHANGES(k) is the share of the
    %   pixels that differ between capture k and capture k+1, SECONDS(k)
    %   the time at which capture k+1 was taken. VERDICT is
    %       "stable"  - enough comparisons in a row match (Matches), the
    %                   last change was Quiet seconds ago or more, and
    %                   MinSeconds have passed
    %       "stopped" - not stable, and GiveUp has been reached
    %       "waiting" - capture again
    %   A time limit alone is no judge: on a loaded runner one comparison
    %   can take seconds, and a layout that needs four matches cannot pass
    %   in a time that fits two. GiveUp therefore counts comparisons too.
    %
    %   [VERDICT, MATCHES, LASTCHANGE] = layoutVerdict(...) also returns
    %   the number of matches in a row at the end, and the time of the last
    %   capture that differed from the one before (0 when none did).
    %
    %   Options:
    %       Tolerance  - largest share of changed pixels that still counts
    %                    as a match (default 0.005, for antialiasing)
    %       Matches    - matches in a row needed (default 4)
    %       Quiet      - seconds needed since the last change (default 3)
    %       MinSeconds - no "stable" before this time (default 0)
    %       GiveUp     - [seconds comparisons]: stop when both are reached
    %                    (default [20 6])
    %       MaxSeconds - stop at this time in any case (default 40)
    %
    %   Example:
    %       addpath tools
    %       layoutVerdict([0.1 0 0 0 0], 1:5)      % "stable"
    %       layoutVerdict([0.1 0 0], [2 4 6])      % "waiting"
    %
    %   See also renderAppGallery, probeAppLayout, exportSettled
    arguments
        changes (1,:) double
        seconds (1,:) double {mustBeEqualLength(changes, seconds)}
        options.Tolerance (1,1) double {mustBeNonnegative} = 0.005
        options.Matches (1,1) double {mustBePositive, mustBeInteger} = 4
        options.Quiet (1,1) double {mustBeNonnegative} = 3
        options.MinSeconds (1,1) double {mustBeNonnegative} = 0
        options.GiveUp (1,2) double {mustBeNonnegative} = [20 6]
        options.MaxSeconds (1,1) double {mustBePositive} = 40
    end
    count = numel(changes);
    last = find(changes > options.Tolerance, 1, 'last');
    lastChange = 0;
    if isempty(last)
        matches = count;
    else
        matches = count - last;
        lastChange = seconds(last);
    end
    verdict = "waiting";
    if count == 0
        return
    end
    now = seconds(end);
    if matches >= options.Matches && now - lastChange >= options.Quiet && now >= options.MinSeconds
        verdict = "stable";
    elseif (now >= options.GiveUp(1) && count >= options.GiveUp(2)) || now >= options.MaxSeconds
        verdict = "stopped";
    end
end

function mustBeEqualLength(a, b)
    if numel(a) ~= numel(b)
        error('patworks:tools:LayoutVerdict', 'Give one time per comparison.');
    end
end
