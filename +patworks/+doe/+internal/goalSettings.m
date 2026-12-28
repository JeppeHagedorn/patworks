function goals = goalSettings(options, numResponses)
    %goalSettings - Check the goals, limits, targets and importance of a search
    %   GOALS = goalSettings(OPTIONS, NUMRESPONSES) checks the fields Goals,
    %   Limits, Targets and Importance of the struct OPTIONS, which mean what
    %   the options of findBestSetting mean. It needs no model, only the number
    %   of responses.
    %
    %   GOALS is a scalar struct. One element (or row) per response:
    %       Kind       - "maximize", "minimize", "target", "limit" or "none"
    %       Limits     - [low high], -Inf and Inf where there is no limit
    %       Limited    - has the response a limit?
    %       Targets, Importance - as given; NaN and 1 where nothing is given
    %   and HasGoal, true when a response is maximized, minimized or has a
    %   target.
    %
    %   The other fields are filled by the caller before goalScore or
    %   scoreOfValues can use GOALS:
    %       Interval   - judge the range of a new run instead of the prediction
    %                    (false here)
    %       Range      - largest minus smallest value of a response in the
    %                    region, 0 when it is the same everywhere
    %       Ends, Rated - ends of the desirability, see goalScales
    %       OutOfReach - responses whose limits do not count in the score
    %       InErrors   - with limits only: measure the distance to a limit in
    %                    standard errors and not as a share of Range
    %       Decide     - does the setting matter for the goals?
    %
    %   Error: patworks:doe:GoalSettings when something does not fit.
    %
    %   See also goalScales, goalScore, responseLimits, patworks.doe.findBestSetting
    known = ["maximize", "minimize", "target", "limit", "none"];
    kind = options.Goals;
    if ~(ischar(kind) || isstring(kind) || iscellstr(kind)) || isempty(kind)
        error('patworks:doe:GoalSettings', ...
            'Give Goals: "%s" for every response.', strjoin(known, """, """));
    end
    kind = reshape(string(kind), 1, []);
    if isscalar(kind), kind = repmat(kind, 1, numResponses); end
    if numel(kind) ~= numResponses || any(ismissing(kind)) || ~all(ismember(kind, known))
        error('patworks:doe:GoalSettings', ...
            'Goals needs one of "%s" for every response (%d).', strjoin(known, """, """), numResponses);
    end
    limits = patworks.doe.internal.responseLimits(options.Limits, numResponses);
    limited = any(isfinite(limits), 2).';
    if all(kind == "none")
        error('patworks:doe:GoalSettings', 'Give at least one goal or limit.');
    end
    wrong = find(kind == "none" & limited, 1);
    if ~isempty(wrong)
        error('patworks:doe:GoalSettings', ...
            'Response %d has the goal "none" but also limits. Use "limit" to keep them.', wrong);
    end
    wrong = find(kind == "limit" & ~limited, 1);
    if ~isempty(wrong)
        error('patworks:doe:GoalSettings', ...
            'Response %d has the goal "limit" but no limit. Give one in Limits, or use "none".', wrong);
    end
    targets = onePerResponse(options.Targets, NaN(1, numResponses), "Targets");
    needed = kind == "target";
    inside = isfinite(targets) & targets > limits(:, 1).' & targets < limits(:, 2).';
    wrong = find(needed & ~inside, 1);
    if ~isempty(wrong)
        error('patworks:doe:GoalSettings', ...
            'Response %d needs a finite value in Targets, strictly inside its limits.', wrong);
    end
    importance = onePerResponse(options.Importance, ones(1, numResponses), "Importance");
    if any(~isfinite(importance) | importance <= 0)
        error('patworks:doe:GoalSettings', 'Importance must be finite and positive.');
    end
    goals = struct('Kind', kind, 'Limits', limits, 'Limited', limited, 'Targets', targets, ...
        'Importance', importance, 'Interval', false, ...
        'HasGoal', any(ismember(kind, ["maximize", "minimize", "target"])), ...
        'Range', NaN(1, numResponses), 'Ends', NaN(numResponses, 2), ...
        'Rated', false(1, numResponses), ...
        'InErrors', false, 'OutOfReach', false(1, numResponses), 'Decide', true);
end

function values = onePerResponse(values, default, name)
    if isnumeric(values) && isempty(values)
        values = default;
        return
    end
    if ~isnumeric(values) || ~isreal(values) || ~isvector(values) || numel(values) ~= numel(default)
        error('patworks:doe:GoalSettings', ...
            '%s needs one number per response (%d).', name, numel(default));
    end
    values = reshape(double(values), 1, []);
end
