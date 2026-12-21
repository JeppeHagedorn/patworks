function result = crossValidateCore(template, X, y, options)
    %crossValidateCore - crossValidate after its argument validation
    %   RESULT = crossValidateCore(TEMPLATE, X, Y, OPTIONS) takes OPTIONS
    %   with every crossValidate option already validated. The searches
    %   (evaluateCandidate) call it directly to add the internal field
    %   ReissueEMWarnings=false: a non-converged MissingX="em" fold is then
    %   left to the candidate's EMNotConverged error instead of warning,
    %   also on parallel workers (the field travels with OPTIONS).
    %
    %   See also patworks.modelSelection.crossValidate,
    %   patworks.modelSelection.internal.runCVFolds
    probe = template;
    if isa(template, 'function_handle') && isempty(y) && isa(X, 'patworks.SpectralData')
        probe = template();   % only to tell a classifier (labels) from a regressor
    end
    [X, y, options.Metadata, options.SampleMetadata] = ...
        patworks.modelSelection.internal.splitRowMetadata( ...
        X, y, options.Metadata, options.SampleMetadata, probe);
    X = patworks.modelSelection.internal.predictorMatrix(template, X);
    result = patworks.modelSelection.internal.runCVFolds(template, X, y, options, []);
end
