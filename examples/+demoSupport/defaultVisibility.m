function visible = defaultVisibility
    %defaultVisibility - Select visible desktop and hidden batch figures
    %   VISIBLE = defaultVisibility returns 'on' in desktop MATLAB and
    %   'off' in batch sessions. Callers can override each demo's Visible.
    %
    %   See also demoSupport.newFigure
    visible = 'off';
    if desktop('-inuse')
        visible = 'on';
    end
end
