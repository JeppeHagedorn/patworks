function execution = planWeightedSolves(groupCount, nJobs, workEstimate, taskName)
    %planWeightedSolves - Schedule grouped weighted least-squares solves
    %   PLAN = planWeightedSolves(G,JOBS,WORK,NAME) returns a parallelPlan
    %   struct for G independent uncertainty-pattern groups, using at most
    %   32 tasks. NJobs="auto" stays serial (Reason
    %   "automatic-small-workload") when WORK, an estimate of the
    %   floating-point operations of one sweep, is below 5e7, so small fits
    %   never start a pool. Explicit requests are passed to parallelPlan.
    %
    %   See also solveWeightedRows, patworks.internal.parallelPlan
    %   (Wentzell et al. 1997, J. Chemometrics 11, 339-366)
    taskCount = max(1, min(32, double(groupCount)));
    automatic = ischar(nJobs) || isstring(nJobs);
    if automatic && workEstimate < 5e7
        execution = patworks.internal.parallelPlan(taskCount, NJobs=1, ...
            WorkEstimate=workEstimate, TaskName=taskName);
        execution.NJobsRequested = "auto";
        execution.Reason = "automatic-small-workload";
        return
    end
    execution = patworks.internal.parallelPlan(taskCount, NJobs=nJobs, ...
        WorkEstimate=workEstimate, TaskName=taskName);
end
