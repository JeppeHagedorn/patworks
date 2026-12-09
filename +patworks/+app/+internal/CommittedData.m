classdef CommittedData < event.EventData
    %CommittedData - Event data of an app window's Committed event
    %   DATA.Result holds what the window's result() returned when the user
    %   pressed the primary action ("Use recipe", ...) or code called
    %   commit(W).
    %
    %   Example:
    %       w = patworks.app.Preprocessing(Visible="off");
    %       listener = addlistener(w, 'Committed', @(~, data) disp(data.Result));
    %       commit(w);
    %       delete(listener); delete(w)
    %
    %   See also patworks.app.internal.AppWindow

    properties (SetAccess = private)
        Result   % What result() of the window returned
    end

    methods
        function data = CommittedData(result)
            data.Result = result;
        end
    end
end
