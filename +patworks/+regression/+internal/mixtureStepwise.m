function [C, selected, execution] = mixtureStepwise(S, X, nonnegative, confidence, nJobs, tolerance, maxIterations, cacheBytes)
    %mixtureStepwise - Select pure-spectrum subsets independently by sample
    %   [C,KEEP,E] = mixtureStepwise(S,X,M,P,JOBS,TOL,ITER) runs forward
    %   target selection per sample with nested-model F tests at confidence P.
    %
    %   Only subsets of the K library spectra occur as designs, whatever the
    %   number of samples. Each chunk of samples therefore keeps what depends
    %   on the subset alone: the singular factors (no bounded member) or the
    %   scaled design and its cross-product (bounded members), the rank and
    %   the critical value of the F test. The solve for a sample is the one
    %   mixtureBlock makes, so results do not depend on what is kept.
    %
    %   [...] = mixtureStepwise(...,BYTES) limits the memory of the kept
    %   subsets, per chunk (default 64 MiB). Beyond the limit a subset is
    %   factorised again whenever it is needed; 0 keeps nothing. The limit
    %   changes the time, not the results.
    %
    %   See also mixtureBlock, mixtureActiveSet, linearFactors, betaincinv

    if nargin < 8
        cacheBytes = 64 * 2^20;
    end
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
        [C, selected] = solveRows(S, X, nonnegative, confidence, tolerance, maxIterations, cacheBytes);
        return
    end

    bounds = round(linspace(0, rows, chunks + 1));
    parts = patworks.internal.executeTasks(@(index) oneChunk(S, ...
        X(bounds(index)+1:bounds(index+1), :), nonnegative, confidence, ...
        tolerance, maxIterations, cacheBytes), execution);
    chunksOut = [parts{:}];
    C = vertcat(chunksOut.C);
    selected = vertcat(chunksOut.Selected);
end

function result = oneChunk(S, X, mask, confidence, tolerance, maxIterations, cacheBytes)
    [C, selected] = solveRows(S, X, mask, confidence, tolerance, maxIterations, cacheBytes);
    result = struct('C', C, 'Selected', selected);
end

function [C, selected] = solveRows(S, X, mask, confidence, tolerance, maxIterations, cacheBytes)
    [k, p] = size(S);
    n = size(X, 1);
    C = zeros(n, k);
    selected = false(n, k);

    % kept{known(key)} is the subset with that key and ranks(...) its rank
    % (NaN until the subset first wins). The empty subset, which is never a
    % candidate, gives the dictionary its key and value types.
    known = dictionary(subsetKey(false(1, k)), 0);
    kept = {};
    ranks = [];
    usedBytes = 0;
    criticalValues = nan(1, p);   % by residual degrees of freedom

    for row = 1:n
        chosen = false(1, k);
        x = X(row, :).';
        old = sum(X(row, :).^2);
        energy = old;
        for addition = 1:min(k, p - 1)
            best = old;
            winner = 0;
            winnerPosition = 0;
            bestValue = [];
            for candidate = find(~chosen)
                trial = chosen;
                trial(candidate) = true;
                key = subsetKey(trial);
                if isKey(known, key)
                    position = known(key);
                    subset = kept{position};
                else
                    position = 0;
                    subset = prepareSubset(S(trial, :), mask(trial));
                    if usedBytes + subset.Bytes <= cacheBytes
                        usedBytes = usedBytes + subset.Bytes;
                        kept{end + 1} = subset; %#ok<AGROW>
                        ranks(end + 1) = NaN; %#ok<AGROW>
                        position = numel(kept);
                        known(key) = position;
                    end
                end
                value = solveSubset(subset, x, tolerance, maxIterations);
                residual = sum((x - subset.Spectra.' * value).^2);
                if residual < best
                    best = residual;
                    winner = candidate;
                    winnerPosition = position;
                    bestValue = value;
                end
            end
            if winner == 0 || old - best <= tolerance * old
                break
            end
            trial = chosen;
            trial(winner) = true;
            if winnerPosition == 0
                subsetRank = rank(S(trial, :));
            else
                if isnan(ranks(winnerPosition))
                    ranks(winnerPosition) = rank(S(trial, :));
                end
                subsetRank = ranks(winnerPosition);
            end
            degrees = p - subsetRank;
            if degrees < 1
                break
            end
            if isnan(criticalValues(degrees))
                u = betaincinv(confidence, 0.5, degrees / 2);
                criticalValues(degrees) = degrees * u / (1 - u);
            end
            statistic = (old - best) / (max(best, realmin) / degrees);
            if statistic <= criticalValues(degrees)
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

function key = subsetKey(trial)
    % One character per library spectrum, so a library of any size has
    % distinct keys (a sum of powers of two would stop at 53 spectra).
    key = string(char('0' + trial));
end

function subset = prepareSubset(spectra, mask)
    % Everything the solves with these spectra (rows) share. Bounded members
    % need the scaled design and cross-product that mixtureBlock forms.
    [m, p] = size(spectra);
    A = spectra.';
    bounded = reshape(logical(mask), [], 1);
    subset = struct('Spectra', spectra, 'Bounded', bounded, 'Unit', 1, ...
        'Design', [], 'Gram', [], 'Factors', [], 'Bytes', 0);
    if any(bounded)
        unit = max(abs(A), [], 'all');
        if unit > 0
            A = A / unit;
            subset.Unit = unit;
        end
        if any(~isfinite(A), 'all')
            error('patworks:regression:NumericalRange', ...
                'The mixture coefficient problem exceeds floating-point range.');
        end
        subset.Design = A;
        subset.Gram = A.' * A;
        if any(~isfinite(subset.Gram), 'all')
            error('patworks:regression:NumericalRange', ...
                'Mixture cross-products exceeded floating-point range; rescale component units.');
        end
        columns = m;
    else
        subset.Factors = patworks.regression.internal.linearFactors(A);
        columns = subset.Factors.Rank;
    end
    % Arrays of 8 bytes per element, and about 2 KB of headers.
    subset.Bytes = 8 * (p * (m + columns) + m * (m + 2)) + 2048;
end

function value = solveSubset(subset, x, tolerance, maxIterations)
    if ~any(subset.Bounded)
        factors = subset.Factors;
        value = factors.V * ((factors.U.' * x) ./ factors.Singular);
        return
    end
    A = subset.Design;
    b = x / subset.Unit;
    if any(~isfinite(b))
        error('patworks:regression:NumericalRange', ...
            'The mixture coefficient problem exceeds floating-point range.');
    end
    h = A.' * b;
    if any(~isfinite(h))
        error('patworks:regression:NumericalRange', ...
            'Mixture cross-products exceeded floating-point range; rescale component units.');
    end
    value = patworks.regression.internal.mixtureActiveSet(A, b, subset.Gram, h, ...
        subset.Bounded, nan(size(A, 2), 1), [], tolerance, maxIterations);
end
