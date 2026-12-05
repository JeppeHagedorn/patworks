function enabled = showSteps(mode)
    %showSteps - Check whether a demo should display its reasoning
    if isstruct(mode) && isscalar(mode) && all(isfield(mode,{'Mode','OnStep','OnObservation'}))
        mode = mode.Mode;
    end
    if islogical(mode) && isscalar(mode)
        enabled = mode;
    elseif (isstring(mode) && isscalar(mode) || ischar(mode) && isrow(mode)) ...
            && string(mode)=="echo"
        enabled = true;
    else
        error('patworks:demos:StepMode','Use PauseBetweenSteps=true, false, or "echo".');
    end
end
