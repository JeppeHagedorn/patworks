function aggregation = resolveAggregation(aggregation, scoring)
    %resolveAggregation - Turn the default Aggregation="auto" into a rule
    %   AGGREGATION = resolveAggregation(AGGREGATION, SCORING) returns
    %   "pooled" (one score over all held-out predictions) for "auto", or
    %   "mean-fold" when SCORING is "model": the estimator's own score method
    %   needs a fitted model, so it cannot score the predictions of several
    %   fold models together. Explicit "pooled"/"mean-fold" are returned as is.
    %
    %   See also patworks.modelSelection.crossValidate, resolveScoring
    aggregation = string(aggregation);
    if aggregation ~= "auto"
        return
    end
    aggregation = "pooled";
    isText = ischar(scoring) && isrow(scoring) || isstring(scoring) && isscalar(scoring);
    if isText && strcmpi(scoring, 'model')
        aggregation = "mean-fold";
    end
end
