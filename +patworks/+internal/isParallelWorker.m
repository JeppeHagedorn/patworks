function value=isParallelWorker()
    %isParallelWorker - Detect workers without starting a parallel pool
    %   VALUE = isParallelWorker returns false without callable PCT.
    %   MATLAB thread workers reject getCurrentTask with a specific public
    %   diagnostic; process workers return their current task object.
    %
    %   See also getCurrentTask, parallelPlan
    value=false;
    if patworks.internal.serialExecutionScope(), return; end
    try
        value=~isempty(getCurrentTask());
    catch problem
        if strcmp(problem.identifier,'parallel:lang:pool:DisallowedParallelFeature')
            value=true;
        elseif any(strcmp(problem.identifier, ...
                {'MATLAB:UndefinedFunction','MATLAB:undefinedVarOrClass'})) && ...
                contains(problem.message,'getCurrentTask')
            value=false;
        else
            rethrow(problem);
        end
    end
end
