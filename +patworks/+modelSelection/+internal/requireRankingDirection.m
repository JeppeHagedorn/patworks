function requireRankingDirection(direction, scoring)
    %requireRankingDirection - Error when a metric has no ranking direction
    %   requireRankingDirection(DIRECTION, SCORING) raises
    %   patworks:modelSelection:MissingDirection unless DIRECTION is
    %   "minimize" or "maximize". Metrics with a target value, such as slope
    %   (ideal 1), have Direction "none": a search cannot rank by them, and up
    %   to 0.20 gridSearch kept its first candidate and the path searches
    %   picked the largest value.
    if any(string(direction) == ["minimize", "maximize"])
        return
    end
    error('patworks:modelSelection:MissingDirection', ...
        ['Scoring "%s" has no better direction (it has a target value), so a ' ...
         'search cannot rank by it. Rank by a callback with an explicit ' ...
         'Direction, e.g. Scoring=@(y, yp) abs(1 - patworks.metrics.slope(y, yp)) ' ...
         'with Direction="minimize".'], string(scoring));
end
