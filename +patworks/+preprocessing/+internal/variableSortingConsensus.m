function couple = variableSortingConsensus(target, reference, basis, tolerances, numIterations, batchSize, stream)
    %variableSortingConsensus - Largest minimal-model consensus for one spectrum couple
    %   C = variableSortingConsensus(T, R, B, TOL, ITER, BATCH, STREAM)
    %   models the target spectrum T (P-by-1) as a*R + B*c, where R is the
    %   reference spectrum (P-by-1) and B the P-by-(K-1) baseline basis, so
    %   the model has K parameters. Each of ITER trials draws K distinct
    %   variables from STREAM, solves the K-by-K system on those variables
    %   and counts the variables whose absolute residual is at most TOL.
    %   Trials are evaluated in blocks of BATCH. The first trial with the
    %   largest count defines the consensus. Rank-deficient trials
    %   (rcond <= 1e-12) are skipped and counted.
    %
    %   TOL is a vector of 1 to 8 tolerances. The subsets and the fitted
    %   models do not depend on the tolerance, so one pass over the trials
    %   gives, for every TOL(t), the consensus a call with TOL(t) alone gives.
    %
    %   C has fields Mask, Count, ValidTrials and RejectedTrials. Mask is a
    %   P-by-1 uint8 that packs the inlier flags of all tolerances into one
    %   byte per variable: bitget(Mask,t) is 1 for the inliers at TOL(t).
    %   Count(t) is their number (1-by-numel(TOL)). ValidTrials and
    %   RejectedTrials are scalars. A couple without a valid trial has a
    %   zero Mask and zero counts.
    %
    %   See also fitVariableSorting, variableSortingBasis
    %   Rabatel, Marini, Walczak & Roger (2020), VSN: Variable sorting for
    %   normalization, J. Chemom. 34(2):e3164.
    p = numel(target);
    order = size(basis, 2) + 1;
    scale = max(abs(reference));
    if ~(scale > 0)
        scale = 1;
    end
    % Column scaling changes only the fitted coefficient, not residuals.
    design = [reference ./ scale, basis];

    % Draw every subset first so the random sequence never depends on
    % batching or on rank outcomes.
    subsets = zeros(numIterations, order);
    for trial = 1:numIterations
        subsets(trial, :) = randperm(stream, p, order);
    end

    % One bit per tolerance; more than 8 tolerances is an index error here.
    numTolerances = numel(tolerances);
    flags = uint8([1 2 4 8 16 32 64 128]);
    flags = flags(1:numTolerances);
    best = zeros(1, numTolerances);
    mask = zeros(p, 1, 'uint8');
    validTrials = 0;
    for first = 1:batchSize:numIterations
        last = min(first + batchSize - 1, numIterations);
        count = last - first + 1;
        coefficients = zeros(order, count);
        usable = false(1, count);
        for slot = 1:count
            rows = subsets(first + slot - 1, :);
            system = design(rows, :);
            if rcond(system) > 1e-12
                usable(slot) = true;
                coefficients(:, slot) = system \ target(rows);
            end
        end
        validTrials = validTrials + nnz(usable);
        if ~any(usable)
            continue
        end
        coefficients = coefficients(:, usable);
        % Elementwise accumulation keeps residuals independent of BLAS
        % threading, so serial and parallel fits select identical inliers.
        fitted = design(:, 1) .* coefficients(1, :);
        for term = 2:order
            fitted = fitted + design(:, term) .* coefficients(term, :);
        end
        residual = abs(fitted - target);
        for t = 1:numTolerances
            inliers = residual <= tolerances(t);
            [blockBest, at] = max(sum(inliers, 1));
            if blockBest > best(t)
                best(t) = blockBest;
                % Replace bit t of every variable, keep the other bits.
                mask = bitor(bitand(mask, bitcmp(flags(t))), ...
                    flags(t) * uint8(inliers(:, at)));
            end
        end
    end
    couple = struct('Mask', mask, 'Count', best, ...
        'ValidTrials', validTrials, 'RejectedTrials', numIterations - validTrials);
end
