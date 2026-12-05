function continuous(gateway)
    %CONTINUOUS - Require a numeric model response or selected class score
    if gateway.Provenance.OutputKind=="class-label"
        error('patworks:explain:ContinuousRequired','SHAP, PDP, ICE, ALE and surrogate explanations require a numeric response or selected ClassLabel score, not class labels.');
    end
end
