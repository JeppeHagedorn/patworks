function count = parallelWorkerLimit(kind)
    %parallelWorkerLimit - Query cold-thread budget or local process capacity
    %   COUNT = parallelWorkerLimit() returns the default cold ThreadPool
    %   worker budget (at most 6, bounded by physical cores).
    %   COUNT = parallelWorkerLimit("processes") returns the configured
    %   local Processes cluster NumWorkers capacity (falling back to logical
    %   processor count when PCT cluster metadata is unavailable).
    arguments
        kind {mustBeTextScalar} = "threads"
    end
    mode = lower(string(kind));
    if mode == "threads"
        cores = 6;
        try
            cores = max(1, double(feature('numcores')));
        catch
        end
        count = min(6, cores);
        return
    end
    if mode ~= "processes" && mode ~= "max"
        error('patworks:parallel:InvalidPoolKind', ...
            'Pool kind must be "threads", "processes", or "max".');
    end
    count = logicalProcessorCount();
    if ~isempty(which('parcluster')) && license('test', 'Distrib_Computing_Toolbox')
        try
            cluster = parcluster('Processes');
            if isprop(cluster, 'NumWorkers') && isfinite(cluster.NumWorkers) && cluster.NumWorkers >= 1
                count = double(cluster.NumWorkers);
            end
        catch
        end
    end
end

function cpus = logicalProcessorCount()
    cpus = str2double(getenv('NUMBER_OF_PROCESSORS'));
    if ~isscalar(cpus) || ~isfinite(cpus) || cpus < 1
        cpus = maxNumCompThreads;
    end
    cpus = max(1, floor(double(cpus)));
end
