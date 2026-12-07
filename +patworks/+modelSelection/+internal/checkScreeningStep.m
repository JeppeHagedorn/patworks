function checkScreeningStep(step)
    %checkScreeningStep - Error unless STEP is an unfitted transformer-like step
    %   Stage options of screenPLS and screeningPlan are unfitted PATworks
    %   Transformers (or objects with IsFitted, fit and transform) or [].
    if isempty(step)
        return
    end
    if ~isobject(step) || ~isscalar(step) || ~isprop(step, 'IsFitted')
        error('patworks:modelSelection:InvalidScreeningStep', ...
            'Stage entries must be unfitted PATworks Transformers, [], or stepGrid cells.');
    end
    if step.IsFitted
        error('patworks:modelSelection:FittedTemplate', ...
            'Every screening stage step must be unfitted.');
    end
end
