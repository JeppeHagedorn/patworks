function visible = defaultVisibility
    %defaultVisibility - Show demo figures unless MATLAB runs a batch job
    %   VISIBLE = defaultVisibility returns 'off' when MATLAB was started
    %   with -batch and 'on' otherwise: the desktop, MATLAB Online and
    %   -nodesktop sessions all show figures. Callers can override each
    %   demo's Visible.
    %
    %   MATLAB Online has no local desktop (desktop('-inuse') is false
    %   there), so the session is not asked whether a desktop is in use.
    %
    %   See also demoSupport.newFigure, batchStartupOptionUsed
    visible = 'on';
    if batchStartupOptionUsed
        visible = 'off';
    end
end
