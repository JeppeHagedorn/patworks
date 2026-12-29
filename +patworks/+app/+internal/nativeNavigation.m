function nativeNavigation(ax, enabled)
%nativeNavigation - MATLAB's own axes toolbar and default interactions on an app plot
%   patworks.app.internal.nativeNavigation(AX) gives the axes AX the
%   navigation MATLAB gives any plot in a uifigure: the default axes
%   toolbar (zoom in, zoom out, pan, restore view and data tips, as MATLAB
%   provides them; it floats over the top right corner of the axes when
%   the pointer is over it, so it takes no room from a tile; off, like the
%   interactions, while a prompt replaces the plot: the appdata
%   PATworksPromptShown, which
%   ScatterView, SpectraView and the lower plots of Diagnostics and
%   Explore set on their axes) and the
%   default interactions (scroll or pinch to zoom, drag to pan,
%   double-click to restore the view). The view is never part of a
%   window's state: zooming changes neither result() nor generateCode().
%
%   nativeNavigation(AX, false) turns the default interactions off (the
%   toolbar stays), for a gesture that needs the drag: a Shift+drag box or
%   a range brushed in "Brush to cut". nativeNavigation(AX, true) turns
%   them on again. nativeNavigation(AX) applies them as last set (on,
%   unless they were turned off): AppWindow calls it on every plot
%   right after the window's first frame, once the plots'
%   ButtonDownFcn are set (never from a timer: it can lay a plot out). Until then (an app window's figure carries the
%   appdata PATworksNavigationDeferred) a call only records the setting.
%
%   A click on a plot still reaches the axes' ButtonDownFcn while the
%   interactions are on, so click and Shift+click selection keep working.
%
%   See also enableDefaultInteractivity, disableDefaultInteractivity,
%       axtoolbar, patworks.app.internal.rememberView,
%       patworks.app.internal.SpectraView,
%       patworks.app.internal.ScatterView

    arguments
        ax
        enabled logical {mustBeScalarOrEmpty} = logical.empty
    end
    for k = 1:numel(ax)
        target = ax(k);
        if ~isvalid(target)
            continue
        end
        on = enabled;
        if isempty(on)
            on = ~isappdata(target, 'PATworksInteractionsOff');
        elseif on
            if isappdata(target, 'PATworksInteractionsOff')
                rmappdata(target, 'PATworksInteractionsOff');
            end
        else
            setappdata(target, 'PATworksInteractionsOff', true);
        end
        if isDeferred(target)
            continue   % the app window applies it after its first frame
        end
        try
            if on && ~isappdata(target, 'PATworksPromptShown')
                enableDefaultInteractivity(target);
            else
                disableDefaultInteractivity(target);
            end
        catch
            % An axes type without built-in interactions: nothing to change.
        end
        try
            if isempty(target.Toolbar) || ~isvalid(target.Toolbar)
                axtoolbar(target, 'default');
            end
            % Under a prompt the button of the toolbar stood alone above an
            % empty area; the view calls again when it takes the prompt
            % away. Not from target.Visible: MATLAB also hides axes while a
            % window is laid out, and no call follows that.
            wanted = matlab.lang.OnOffSwitchState(~isappdata(target, 'PATworksPromptShown'));
            if string(target.Toolbar.Visible) ~= string(wanted)
                target.Toolbar.Visible = wanted;
            end
        catch
            % An axes without a toolbar here: the interactions still work.
        end
    end
end

function tf = isDeferred(target)
    % An app window between its build and its first frame (AppWindow sets
    % this on its figure): what is set is recorded, applied afterwards.
    fig = ancestor(target, 'figure');
    tf = ~isempty(fig) && isappdata(fig, 'PATworksNavigationDeferred');
end
