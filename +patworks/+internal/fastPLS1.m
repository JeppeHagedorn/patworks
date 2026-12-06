function value = fastPLS1(state)
    %fastPLS1 - Query or switch the batched PLS1 resampling engines
    %   TF = patworks.internal.fastPLS1() is true when the batched PLS1
    %   engines (docs/PERFORMANCE.md, "Batched PLS1 resampling") may replace
    %   repeated PLS fits in MCUVESelector, mccvOutlierMap, bootstrapPLS,
    %   plsPathSearch, intervalPLSSearch, multiIntervalPLSSearch,
    %   CARSSelector, permutationTest (with plsCVWorkflow) and
    %   selectionStability (with plsSelectionWorkflow). They are on by
    %   default and change results only at the level of round-off
    %   (docs/PERFORMANCE.md gives the measured agreement).
    %
    %   CLEANUP = patworks.internal.fastPLS1("off") switches them off until
    %   CLEANUP is cleared or goes out of scope (the previous setting is then
    %   restored); use it to compare the batched and the exact path in one
    %   session. patworks.internal.fastPLS1("off") without an output switches
    %   them off for the rest of the session; "on" switches them back on.
    %   The environment variable PATWORKS_FAST_PLS1=off sets the initial
    %   state (also on parallel workers, which do not share this switch).
    %
    %   Example:
    %       scope = patworks.internal.fastPLS1("off");   % exact path only
    %       uve = fit(patworks.featureSelection.MCUVESelector(TopK=20, NumResamples=20), ...
    %           randn(30, 60), randn(30, 1));
    %       clear scope                                    % previous setting again
    %
    %   See also patworks.featureSelection.MCUVESelector,
    %   patworks.modelSelection.permutationTest

    if nargin == 0
        value = switchState();
        return
    end
    patworks.internal.mustBeOnOff(state);
    enabled = patworks.internal.onOff(state) == "on";
    previous = switchState();
    switchState(enabled);
    value = [];
    if nargout > 0
        value = onCleanup(@() switchState(previous));
    end
end

function current = switchState(newValue)
    persistent enabled
    if isempty(enabled)
        setting = lower(strtrim(string(getenv('PATWORKS_FAST_PLS1'))));
        enabled = ~any(setting == ["off", "0", "false"]);
    end
    if nargin > 0
        enabled = logical(newValue);
    end
    current = enabled;
end
