function value = goalValue(goals, k, response)
    %goalValue - Value of response K on a scale where more is better
    %   VALUE = goalValue(GOALS, K, RESPONSE) turns values of response K, an
    %   array of any size, into the response itself for the goal "maximize", its
    %   negative for "minimize" and minus the distance to the target for
    %   "target", in response units. GOALS is described in goalSettings.
    %
    %   See also scoreOfDraws, goalSettings
    switch goals.Kind(k)
        case "maximize"
            value = response;
        case "minimize"
            value = -response;
        otherwise
            value = -abs(response - goals.Targets(k));
    end
end
