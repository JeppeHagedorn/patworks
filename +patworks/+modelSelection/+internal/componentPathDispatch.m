function value = componentPathDispatch(action, argument)
    %componentPathDispatch - Switch and count the shared PLS component paths
    %   TF = componentPathDispatch() is true while gridSearch and the Model
    %   app may cross-validate PLS candidates that differ only in
    %   NumComponents on one shared fit per fold (the default).
    %   OLD = componentPathDispatch("enable", TF) sets it and returns the
    %   previous value; tests turn it off to get the independent fits, the
    %   reference the shared route must reproduce.
    %   N = componentPathDispatch("saved") is the number of PLS fits the
    %   shared route has saved since componentPathDispatch("reset");
    %   componentPathDispatch("record", K) adds K (runCVFolds).
    %
    %   See also patworks.modelSelection.internal.runCVFolds
    persistent enabled saved
    if isempty(enabled)
        enabled = true;
        saved = 0;
    end
    if nargin == 0
        value = enabled;
        return
    end
    switch string(action)
        case "enable"
            value = enabled;
            enabled = logical(argument);
        case "record"
            saved = saved + double(argument);
            value = saved;
        case "saved"
            value = saved;
        case "reset"
            value = saved;
            saved = 0;
        otherwise
            error('patworks:modelSelection:PathDispatchAction', ...
                'Unknown action "%s".', string(action));
    end
end
