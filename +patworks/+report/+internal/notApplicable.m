function [tf, identifiers] = notApplicable(problem)
    %notApplicable - True for errors that mean "this plot does not apply to this model or data"
    %   [TF,IDS] = notApplicable(ERR) is true when ERR.identifier is one of
    %   IDS, the documented reasons a report section may skip a plot or a
    %   statistic:
    %       patworks:plot:UnsupportedModel     - T², Q or contributions of a model
    %                                            without a PCA/PLS latent space
    %       patworks:plot:NoScores, NoLoadings, NoWeights, NoCoefficients,
    %       NoExplainedVariance                - the model does not hold them
    %       patworks:plot:Components           - fewer components than the plot needs
    %       patworks:plot:NoReference, TooFewSamples, NeedsData
    %                                          - too few reference values or samples
    %       patworks:plot:NoSimultaneous, patworks:plot:Axis
    %                                          - bootstrap result without that band,
    %                                            or on another axis (variable selection)
    %       patworks:plot:Classifier, ClassScoresModel, Classes
    %                                          - class distances of an unsupported
    %                                            classifier or with one class
    %       patworks:featureSelection:InvalidModel    - VIP / selectivity ratio of a non-PLS model
    %       patworks:diagnostics:InfluenceUnsupported, InfluenceComponents,
    %       InfluenceCalibrationOnly, InfluencePrefix
    %                                          - Cook's distance not defined
    %                                            for the model or its steps
    %       patworks:plot:TimeColumn           - the Time column is not numeric,
    %                                            datetime or duration
    %       patworks:report:TooFewSamples      - too few samples for the
    %                                            permutation importance
    %   Every other error, including a ResponseMismatch, is not "not
    %   applicable": the report functions still replace the item by a note,
    %   but record it as unexpected (Report.NotShown.Expected false) and warn.
    identifiers = ["patworks:plot:UnsupportedModel", "patworks:plot:NoScores", ...
        "patworks:plot:NoLoadings", "patworks:plot:NoWeights", "patworks:plot:NoCoefficients", ...
        "patworks:plot:NoExplainedVariance", "patworks:plot:Components", ...
        "patworks:plot:NoReference", "patworks:plot:TooFewSamples", "patworks:plot:NeedsData", ...
        "patworks:plot:NoSimultaneous", "patworks:plot:Axis", "patworks:plot:Classifier", ...
        "patworks:plot:ClassScoresModel", "patworks:plot:Classes", ...
        "patworks:featureSelection:InvalidModel", "patworks:diagnostics:InfluenceUnsupported", ...
        "patworks:diagnostics:InfluenceComponents", "patworks:diagnostics:InfluenceCalibrationOnly", ...
        "patworks:diagnostics:InfluencePrefix", "patworks:plot:TimeColumn", ...
        "patworks:report:TooFewSamples"];
    tf = any(string(problem.identifier) == identifiers);
end
