function [Y,flags] = parallelRows(nRows,nJobs,fn)
    %parallelRows - Apply ordered row chunks with automatic pool reuse
    %   Y = parallelRows(N,JOBS,FN) calls FN(FIRST,LAST) using inclusive
    %   one-based bounds and concatenates returned numeric matrices by row.
    %   JOBS="auto" starts or reuses a pool when available. Empty or one
    %   JOBS runs in base MATLAB without accessing a pool.
    %
    %   Positive requests bound task concurrency. Negative requests use
    %   max(1,availableProcessors+1+JOBS), matching joblib's core-relative
    %   convention. An existing pool is reused without deletion/resizing.
    %   New thread pools use the shared six-worker budget. Active
    %   tasks are also bounded by the rows, jobs and available CPUs.
    %
    %   [Y,FLAGS] also requests a scalar logical flag from each chunk. The
    %   caller reduces those flags, keeping warnings on the client once.
    %   Parallel errors propagate; use NJobs=1 explicitly for serial fallback.
    arguments
        nRows (1,1) {mustBeNumeric,mustBeInteger,mustBePositive}
        nJobs {patworks.internal.mustBeParallelJobs}
        fn (1,1) {mustBeA(fn,'function_handle')}
    end
    outputs = 1+(nargout>1);
    flags = false(1,0);
    [execution,pool] = patworks.internal.parallelPlan(nRows,NJobs=nJobs,TaskName="row chunks");
    if execution.Method=="serial"
        if outputs==1
            Y = fn(1,nRows);
        else
            [Y,flag] = fn(1,nRows);
            flags = logical(flag);
        end
        return
    end
    chunkSize = ceil(nRows/execution.Concurrency);
    starts = 1:chunkSize:nRows;
    futures = cell(1,numel(starts));
    parts = cell(size(futures));
    flags = false(size(futures));
    try
        for index = 1:numel(starts)
            first = starts(index);
            last = min(first+chunkSize-1,nRows);
            futures{index} = parfeval(pool,fn,outputs,first,last);
        end
        cleanup = onCleanup(@() cancelPending(futures)); %#ok<NASGU>
        for index = 1:numel(futures)
            if outputs==1
                parts{index} = fetchOutputs(futures{index});
            else
                [parts{index},flags(index)] = fetchOutputs(futures{index});
            end
        end
    catch problem
        cancelPending(futures);
        rethrow(problem);
    end
    Y = vertcat(parts{:});
end

function cancelPending(futures)
    for index = 1:numel(futures)
        if ~isempty(futures{index})
            cancel(futures{index});
        end
    end
end
