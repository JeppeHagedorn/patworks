function [C, selected, execution] = mixtureStepwise(S, X, nonnegative, confidence, nJobs, tolerance, maxIterations)
    %mixtureStepwise - Select pure-spectrum subsets independently by sample
    %   [C,KEEP,E] = mixtureStepwise(S,X,M,P,JOBS,TOL,ITER) runs forward
    %   target selection per sample with nested-model F tests at confidence P.
    %
    %   See also mixtureBlock, betaincinv

    unit = max(abs(S), [], 'all');
    if unit > 0
        S = S / unit;
        X = X / unit;
    end
    if any(~isfinite(X), 'all')
        error('patworks:regression:NumericalRange', ...
            'The stepwise coefficient problem exceeds floating-point range.');
    end

    rows = size(X, 1);
    chunks = min(rows, 32);
    execution = patworks.internal.parallelPlan(chunks, NJobs=nJobs, ...
        WorkEstimate=double(numel(X)) * size(S, 1)^3, TaskName="stepwise CLS sample chunks");
    if execution.Method == "serial"
        [C, selected] = solveRows(S, X, nonnegative, confidence, tolerance, maxIterations);
        return
    end

    bounds = round(linspace(0, rows, chunks + 1));
    parts = patworks.internal.executeTasks(@(index) oneChunk(S, ...
        X(bounds(index)+1:bounds(index+1), :), nonnegative, confidence, tolerance, maxIterations), execution);
    chunksOut = [parts{:}];
    C = vertcat(chunksOut.C);
    selected = vertcat(chunksOut.Selected);
end

function result = oneChunk(S, X, mask, confidence, tolerance, maxIterations)
    [C, selected] = solveRows(S, X, mask, confidence, tolerance, maxIterations);
    result = struct('C', C, 'Selected', selected);
end

function [C, selected] = solveRows(S, X, mask, confidence, tolerance, maxIterations)
    [k, p] = size(S);
    n = size(X, 1);
    C = zeros(n, k);
    selected = false(n, k);

    for row = 1:n
        chosen = false(1, k);
        old = sum(X(row, :).^2);
        energy = old;
        for addition = 1:min(k, p - 1)
            best = old;
            winner = 0;
            bestValue = [];
            for candidate = find(~chosen)
                trial = chosen;
                trial(candidate) = true;
                value = patworks.regression.internal.mixtureBlock( ...
                    S(trial, :).', X(row, :).', mask(trial), [], [], 1, tolerance, maxIterations);
                residual = sum((X(row, :).' - S(trial, :).' * value).^2);
                if residual < best
                    best = residual;
                    winner = candidate;
                    bestValue = value;
                end
            end
            if winner == 0 || old - best <= tolerance * old
                break
            end
            trial = chosen;
            trial(winner) = true;
            degrees = p - rank(S(trial, :));
            if degrees < 1
                break
            end
            u = betaincinv(confidence, 0.5, degrees / 2);
            critical = degrees * u / (1 - u);
            statistic = (old - best) / (max(best, realmin) / degrees);
            if statistic <= critical
                break
            end
            chosen = trial;
            old = best;
            C(row, :) = 0;
            C(row, chosen) = bestValue;
            if best <= tolerance^2 * energy
                break
            end
        end
        selected(row, :) = chosen;
    end
end
