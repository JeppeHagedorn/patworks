function value=serialExecutionScope(nJobs)
    %serialExecutionScope - Retain an explicit serial policy across callbacks
    %   CLEANUP = serialExecutionScope(JOBS) enters a client serial scope
    %   only for JOBS=1 or empty numeric input. Retain CLEANUP until the
    %   whole operation returns. Automatic/parallel requests return [].
    %
    %   ACTIVE = serialExecutionScope queries the current client scope.
    %   Workers already suppress nested scheduling and enter no scope.
    %   Cleanup restores nested policy even when callbacks raise errors.
    %
    %   See also parallelPlan, onCleanup
    if nargin==0
        value=scopeState(0)>0; return
    end
    patworks.internal.mustBeParallelJobs(nJobs);
    value=[];
    if ~isnumeric(nJobs) || ~(isempty(nJobs) || nJobs==1), return; end
    if patworks.internal.isParallelWorker(), return; end
    scopeState(1);
    value=onCleanup(@() scopeState(-1));
end

function count=scopeState(change)
    persistent depth
    if isempty(depth), depth=0; end
    depth=max(0,depth+change);
    count=depth;
end
