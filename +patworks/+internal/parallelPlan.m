function [execution, pool] = parallelPlan(taskCount, options)
    %parallelPlan - Choose bounded automatic, forced or serial execution
    %   PLAN = parallelPlan(N, NJobs="auto", WorkEstimate=W, Pool=P) schedules
    %   independent tasks on a parallel pool when available.
    %   [PLAN, POOL] also returns the pool used by a parallel plan.
    %
    %   Numeric NJobs=1 or [] selects serial execution. Other nonzero
    %   integer requests force parallel execution up to available capacity.
    %   Negative counts use the available-CPU/pool-relative convention.
    %   A worker always uses serial execution, preventing nested pools.
    %
    %   Existing pools (Threads or Processes, e.g. 14-20 workers) are reused
    %   at full worker capacity without resizing or deletion. Cold automatic
    %   requests start a fast ThreadPool bounded by parallelWorkerLimit();
    %   cold explicit requests exceeding the ThreadPool budget or setting
    %   Pool="processes" start a local Processes pool up to its capacity.
    %
    %   See also executeTasks, poolConstant, gcp, parpool
    arguments
        taskCount (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive}
        options.NJobs {patworks.internal.mustBeParallelJobs} = "auto"
        options.WorkEstimate (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonnegative} = 0
        options.TaskName {mustBeTextScalar} = "tasks"
        options.Pool {mustBeTextScalar} = "auto"
    end

    poolKind = lower(string(options.Pool));
    if ~ismember(poolKind, ["auto", "threads", "processes"])
        error('patworks:parallel:InvalidPoolKind', ...
            'Pool must be "auto", "threads", or "processes".');
    end

    n = double(taskCount);
    work = double(options.WorkEstimate);
    jobs = options.NJobs;
    automatic = ischar(jobs) || isstring(jobs);
    if automatic
        jobs = "auto";
    end

    threadBudget = patworks.internal.parallelWorkerLimit("threads");
    pool = [];
    execution = struct( ...
        'Method', "serial", ...
        'Backend', "for", ...
        'Concurrency', 1, ...
        'PoolType', "", ...
        'Reason', "", ...
        'TaskCount', n, ...
        'NJobsRequested', jobs, ...
        'WorkEstimate', work, ...
        'TaskName', string(options.TaskName), ...
        'WarmPoolWorkThreshold', 0, ...
        'ColdPoolWorkThreshold', 0, ...
        'AutoWorkerLimit', threadBudget, ...
        'AvailabilityChecked', false, ...
        'ParallelAvailable', false, ...
        'PoolDiagnostic', "");

    if ~automatic && (isempty(jobs) || jobs == 1)
        execution.Reason = "explicit-serial";
        return
    end
    if n == 1
        execution.Reason = "single-task";
        return
    end
    if patworks.internal.isParallelWorker()
        execution.Reason = "inside-worker";
        return
    end
    if patworks.internal.serialExecutionScope()
        execution.Reason = "serial-scope";
        return
    end

    available = ~isempty(which('parpool')) && ~isempty(which('gcp')) && ...
        license('test', 'Distrib_Computing_Toolbox');
    execution.AvailabilityChecked = true;
    execution.ParallelAvailable = available;
    if ~available
        if automatic
            execution.Reason = "parallel-unavailable";
            return
        end
        error('patworks:parallel:ParallelUnavailable', ...
            'Parallel execution requires PCT. Use NJobs=1 for serial execution.');
    end

    currentPool = gcp('nocreate');
    cpus = detectProcessorCapacity(currentPool);

    if ~isempty(currentPool)
        poolCapacity = double(currentPool.NumWorkers);
        if automatic
            requested = poolCapacity;
        else
            requested = resolveNumericJobs(double(jobs), max(cpus, poolCapacity));
        end
        workers = min([n, requested, poolCapacity]);
        if workers <= 1
            execution.Reason = "single-worker";
            return
        end
        pool = currentPool;
    else
        if automatic && poolKind ~= "processes"
            targetProfile = 'Threads';
            poolSize = min(threadBudget, cpus);
            requested = poolSize;
        else
            processCap = patworks.internal.parallelWorkerLimit("processes");
            maxCap = max(cpus, processCap);
            if automatic
                requested = processCap;
            else
                requested = resolveNumericJobs(double(jobs), maxCap);
            end
            if poolKind == "processes" || (poolKind == "auto" && requested > threadBudget)
                targetProfile = 'Processes';
                poolSize = min(requested, processCap);
            else
                targetProfile = 'Threads';
                poolSize = min(max(requested, min(threadBudget, cpus)), threadBudget);
            end
        end

        workers = min([n, requested, poolSize]);
        if workers <= 1
            execution.Reason = "single-worker";
            return
        end
        try
            pool = parpool(targetProfile, poolSize);
        catch cause
            if automatic
                execution.Reason = "pool-unavailable";
                execution.PoolDiagnostic = string(cause.identifier);
                return
            end
            problem = MException('patworks:parallel:ParallelPoolUnavailable', ...
                'Could not create a pool. Start a compatible pool or use NJobs=1.');
            throw(addCause(problem, cause));
        end
    end

    execution.Method = "parallel";
    execution.Backend = "parfor";
    execution.Concurrency = min(workers, double(pool.NumWorkers));
    execution.PoolType = string(class(pool));
    if automatic
        execution.Reason = "automatic-parallel";
    else
        execution.Reason = "explicit-parallel";
    end
end

function requested = resolveNumericJobs(jobs, capacity)
    if jobs < 0
        requested = max(1, capacity + 1 + jobs);
    else
        requested = jobs;
    end
end

function cpus = detectProcessorCapacity(currentPool)
    cpus = str2double(getenv('NUMBER_OF_PROCESSORS'));
    if usejava('jvm')
        runtime = java.lang.Runtime.getRuntime();
        cpus = double(runtime.availableProcessors());
    end
    if ~isscalar(cpus) || ~isfinite(cpus) || cpus < 1
        cpus = maxNumCompThreads;
    end
    cpus = max(1, floor(double(cpus)));
    if ~isempty(currentPool)
        cpus = max(cpus, double(currentPool.NumWorkers));
    end
end
