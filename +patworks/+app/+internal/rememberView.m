function rememberView(ax)
%rememberView - Make the current limits the view MATLAB restores
%   patworks.app.internal.rememberView(AX) records the current limits of
%   the axes AX as the view that MATLAB's Restore View (axes toolbar) and
%   double-click return to, with the documented zoom(AX,'reset'). MATLAB
%   stores that view at the first zoom or pan; when a window later draws
%   new data with new limits, the stored view would bring back limits of
%   the old data. AppWindow calls this after every redraw for each plot
%   whose limits the redraw changed, and the views call it when they reset
%   their view, so a redraw with new limits drops the saved view.
%
%   See also zoom, patworks.app.internal.nativeNavigation

    for k = 1:numel(ax)
        target = ax(k);
        if ~isvalid(target)
            continue
        end
        try
            zoom(target, 'reset');
        catch
            % No stored view for this axes here: nothing to forget.
        end
    end
end
