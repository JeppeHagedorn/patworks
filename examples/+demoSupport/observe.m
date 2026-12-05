function observe(mode,value)
    %observe - Present measured evidence at the step that produced it
    %   Figures stay interactive. runDemos can also record their current state.
    if ~isstruct(mode) && ~demoSupport.showSteps(mode)
        return
    end
    if isscalar(value) && isa(value,'matlab.ui.Figure')
        drawnow
        if isstruct(mode)
            mode.OnObservation(value);
        end
    else
        if demoSupport.showSteps(mode)
            disp(value);
        end
        if isstruct(mode)
            mode.OnObservation(formattedDisplayText(value,SuppressMarkup=true,LineSpacing="compact"));
        end
    end
end
