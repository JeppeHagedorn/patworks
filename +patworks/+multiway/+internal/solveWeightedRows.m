function [T, qrCount] = solveWeightedRows(Y, B, patterns, execution)
    %solveWeightedRows - Independent-error weighted least-squares fit of each row
    %   T = solveWeightedRows(Y,B,P,PLAN) returns, for every row y_i of the
    %   m-by-p matrix Y, the coefficients t_i (row i of the m-by-R output)
    %   minimizing sum(((y_i - t_i*B.') .* w).^2), where w is the inverse
    %   standard-deviation pattern of row i in the grouping P from
    %   groupUncertaintyPatterns. This is the maximum-likelihood projection
    %   of a row onto the column space of B for independent Gaussian errors
    %   (Wentzell et al. 1997, eqs. for uncorrelated errors).
    %
    %   Each pattern group uses one thin QR factorization of diag(w)*B; its
    %   rows are solved together as one right-hand-side block. Every row is
    %   first divided by its own largest absolute value and the coefficients
    %   are restored afterwards, so tiny and huge rows do not interact.
    %   A numerically rank-deficient weighted basis falls back to the
    %   minimum-norm solution (lsqminnorm). PLAN is a parallelPlan struct;
    %   parallel plans distribute pattern groups over PLAN.TaskCount tasks.
    %
    %   [T,QR] also returns the number of QR factorizations computed.
    %
    %   See also groupUncertaintyPatterns, fitWeightedPCA,
    %   patworks.internal.executeTasks
    %   (Wentzell et al. 1997, J. Chemometrics 11, 339-366;
    %    Andrews & Wentzell 1997, Anal. Chim. Acta 350, 341-352)
    m = size(Y, 1);
    R = size(B, 2);
    T = zeros(m, R);
    if execution.Method ~= "parallel"
        [rows, values] = solveGroups(Y, B, patterns, 1:patterns.Count);
        T(rows, :) = values;
        qrCount = patterns.Count;
        return
    end

    taskCount = double(execution.TaskCount);
    sizes = cellfun(@numel, patterns.Members);
    [~, bySize] = sort(sizes, 'descend');
    lists = cell(taskCount, 1);
    for slot = 1:numel(bySize)
        task = mod(slot - 1, taskCount) + 1;
        lists{task}(end + 1) = bySize(slot);
    end
    parts = patworks.internal.executeTasks( ...
        @(task) solveTask(Y, B, patterns, lists{task}), execution);
    for task = 1:taskCount
        T(parts{task}{1}, :) = parts{task}{2};
    end
    qrCount = patterns.Count;
end

function part = solveTask(Y, B, patterns, list)
    [rows, values] = solveGroups(Y, B, patterns, list);
    part = {rows, values};
end

function [rows, values] = solveGroups(Y, B, patterns, list)
    R = size(B, 2);
    if isempty(list)
        rows = zeros(0, 1);
        values = zeros(0, R);
        return
    end
    rows = vertcat(patterns.Members{list});
    values = zeros(numel(rows), R);
    offset = 0;
    for group = reshape(list, 1, [])
        members = patterns.Members{group};
        count = numel(members);
        w = patterns.Weights(group, :).';
        A = B .* w;
        block = Y(members, :);
        scale = max(abs(block), [], 2);
        scale(scale == 0) = 1;
        rhs = (block ./ scale).' .* w;
        [Q, F] = qr(A, "econ");
        d = abs(diag(F));
        if isempty(d) || ~all(isfinite(d)) || min(d) <= max(size(A)) * eps(max(d))
            solution = lsqminnorm(A, rhs);
        else
            solution = F \ (Q.' * rhs);
        end
        values(offset + (1:count), :) = (solution .* scale.').';
        offset = offset + count;
    end
end
