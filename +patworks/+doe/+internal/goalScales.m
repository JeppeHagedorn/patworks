function goals = goalScales(goals, bestAlone, worst, top)
    %goalScales - The two ends of the desirability of every response with a goal
    %   GOALS = goalScales(GOALS, BESTALONE, WORST, TOP) fills Ends and Rated of
    %   GOALS, the output of goalSettings with its field Range. BESTALONE holds
    %   per response the best value it can reach as the only goal, WORST and TOP
    %   the smallest and largest value in the region (1-by-responses).
    %
    %   A scale ends at the limits. Without a limit the good end is BESTALONE
    %   and the poor end the worst value in the region; a target reaches one
    %   Range to that side, or to the farthest value if that is farther. Rated
    %   is false, and Ends NaN, for a response without a scale.
    %
    %   See also goalSettings, scoreOfValues, patworks.doe.desirability
    for k = find(ismember(goals.Kind, ["maximize", "minimize", "target"]))
        low = goals.Limits(k, 1);
        high = goals.Limits(k, 2);
        switch goals.Kind(k)
            case "maximize"
                if isinf(low), low = worst(k); end
                if isinf(high), high = bestAlone(k); end
            case "minimize"
                if isinf(low), low = bestAlone(k); end
                if isinf(high), high = top(k); end
            otherwise
                if isinf(low), low = min(worst(k), goals.Targets(k) - goals.Range(k)); end
                if isinf(high), high = max(top(k), goals.Targets(k) + goals.Range(k)); end
        end
        goals.Rated(k) = goals.Range(k) > 0 && ...
            high - low > 1e-10*max(abs([low high goals.Range(k)]));
        if goals.Rated(k), goals.Ends(k, :) = [low high]; end
    end
end
