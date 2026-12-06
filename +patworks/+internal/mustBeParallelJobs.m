function mustBeParallelJobs(value)
    %mustBeParallelJobs - Validate automatic or numeric worker requests
    %   mustBeParallelJobs(VALUE) accepts "auto", empty numeric input,
    %   or a finite real nonzero integer scalar. Logical values reject.
    %
    %   See also mustBeNJobs, parallelPlan
    automatic=(isstring(value) && isscalar(value) && ~ismissing(value) || ...
        ischar(value) && isrow(value)) && strcmp(value,'auto');
    numeric=isnumeric(value) && isreal(value) && ...
        (isempty(value) || isscalar(value) && isfinite(value) && ...
        value~=0 && fix(value)==value);
    if ~automatic && ~numeric
        error('patworks:parallel:InvalidNJobs', ...
            'NJobs must be auto, empty numeric input, or a finite nonzero real integer.');
    end
end
