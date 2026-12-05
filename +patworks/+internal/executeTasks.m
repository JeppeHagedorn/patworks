function values = executeTasks(taskFcn, execution, taskOrder)
    %executeTasks - Collect independent tasks in stable input order
    %   VALUES = executeTasks(F, PLAN, ORDER) evaluates F(INDEX) once per
    %   task. Optional permutation ORDER schedules heavy tasks first (LPT)
    %   under parfor while retaining exact 1:N output placement and
    %   deterministic first-input-order error reporting.
    %
    %   See also parallelPlan, candidateTaskOrder
    arguments
        taskFcn (1,1) {mustBeA(taskFcn, 'function_handle')}
        execution (1,1) {mustBeA(execution, 'struct')}
        taskOrder = []
    end
    n = double(execution.TaskCount);
    values = cell(n, 1);
    if execution.Method == "parallel"
        if isempty(taskOrder)
            order = 1:n;
        else
            order = reshape(double(taskOrder), 1, []);
        end
        scheduledValues = cell(n, 1);
        scheduledProblems = cell(n, 1);
        workers = double(execution.Concurrency);
        parfor (slot = 1:n, workers)
            idx = order(slot);
            try
                scheduledValues{slot} = feval(taskFcn, idx);
            catch problem
                scheduledProblems{slot} = problem;
            end
        end
        problems = cell(n, 1);
        for slot = 1:n
            idx = order(slot);
            values{idx} = scheduledValues{slot};
            problems{idx} = scheduledProblems{slot};
        end
        for index = 1:n
            if ~isempty(problems{index})
                rethrow(problems{index});
            end
        end
    else
        for index = 1:n
            values{index} = taskFcn(index);
        end
    end
end
