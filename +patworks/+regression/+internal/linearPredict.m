function [Y, execution] = linearPredict(X, B, intercept, nJobs)
    %linearPredict - Multiply fitted coefficients in ordered row chunks
    %   Y = linearPredict(X,B,I,JOBS) calculates X*B+I without refitting.
    %   [Y,E] also reports the actual serial or parfor execution plan.
    %
    %   See also patworks.internal.parallelPlan
    n = size(X, 1);
    chunks = min(n, 32);
    execution = patworks.internal.parallelPlan(chunks, NJobs=nJobs, ...
        WorkEstimate=double(numel(X)) * size(B, 2), TaskName="linear prediction chunks");
    if execution.Method == "serial"
        Y = X * B + intercept;
        return
    end
    bounds = round(linspace(0, n, chunks + 1));
    parts = patworks.internal.executeTasks(@(index) ...
        X(bounds(index) + 1:bounds(index + 1), :) * B + intercept, execution);
    Y = vertcat(parts{:});
end
