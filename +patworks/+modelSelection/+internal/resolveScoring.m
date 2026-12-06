function scoring = resolveScoring(scoring, estimator, y)
    %resolveScoring - Turn the default Scoring="auto" into a metric name
    %   SCORING = resolveScoring(SCORING, ESTIMATOR, Y) returns SCORING
    %   unchanged unless it is the text "auto". "auto" becomes "accuracy"
    %   when ESTIMATOR (the last step of a Pipeline, the BaseModel of a
    %   wrapper) is a classifier (PLSDA, SIMCA, SVMDA, MatlabEstimator with
    %   Task="classification") or Y holds labels (not numeric), and "rmse"
    %   otherwise. ESTIMATOR may be [] when it is not known.
    %
    %   See also patworks.modelSelection.crossValidate, resolveAggregation
    isText = ischar(scoring) && isrow(scoring) || isstring(scoring) && isscalar(scoring);
    if ~isText || ~strcmpi(scoring, 'auto')
        return
    end
    if patworks.internal.isClassifier(estimator) || ~isnumeric(y)
        scoring = "accuracy";
    else
        scoring = "rmse";
    end
end
