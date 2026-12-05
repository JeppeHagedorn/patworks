function holder = poolConstant(value, execution)
    %poolConstant - Share read-only arrays across ProcessPool workers once
    %   HOLDER = poolConstant(VALUE, PLAN) wraps VALUE in a
    %   parallel.pool.Constant when PLAN executes on a ProcessPool, avoiding
    %   repeated closure IPC serialization across candidate/fold tasks.
    %   Serial and ThreadPool plans return a zero-copy struct with .Value.
    %
    %   See also parallelPlan, executeTasks
    arguments
        value
        execution (1,1) struct
    end
    if isfield(execution, 'Method') && execution.Method == "parallel" && ...
            isfield(execution, 'PoolType') && ...
            startsWith(string(execution.PoolType), "parallel.ProcessPool") && ...
            ~isempty(which('parallel.pool.Constant'))
        holder = parallel.pool.Constant(value);
    else
        holder = struct('Value', {value});
    end
end
