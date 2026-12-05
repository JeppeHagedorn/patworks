function fit = itdDecisions(model,C,Q)
    %itdDecisions - Evaluate a fixed score scale and decision thresholds
    fit.Contributions = C;
    fit.Q = Q;
    fit.Scores = (C-model.ClutterMeanContribution)./model.ScoreScale;
    positive = C>model.CoefficientResolution;
    fit.Possible = positive & fit.Scores>model.LowThreshold;
    fit.Detected = positive & fit.Scores>model.HighThreshold;
    fit.NoCall = Q>model.QLimit;
    fit.Model = model;
end
