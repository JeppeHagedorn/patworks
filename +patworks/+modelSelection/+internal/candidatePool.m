function [pool,concurrency] = candidatePool(count,nJobs)
    %candidatePool - Resolve bounded candidate concurrency
    %   [POOL,N] = candidatePool(COUNT,JOBS) returns an existing pool or
    %   creates a bounded thread pool. Serial requests return an empty pool.
    %   Existing pools are neither resized nor deleted.
    %
    %   See also patworks.modelSelection.gridSearch
    arguments
        count (1,1) {mustBeNumeric,mustBeInteger,mustBePositive}
        nJobs {patworks.internal.mustBeParallelJobs}
    end
    [plan,pool] = patworks.internal.parallelPlan(count,NJobs=nJobs,TaskName="candidate search");
    concurrency = plan.Concurrency;
end
