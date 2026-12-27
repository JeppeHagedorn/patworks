function [df, basis] = errorDegreesOfFreedom(matrix, added)
    %errorDegreesOfFreedom - Degrees of freedom of each group of columns in turn
    %   DF = errorDegreesOfFreedom(X, ADDED) returns how many dimensions each
    %   matrix in the cell row ADDED contributes to the span of X and of the
    %   matrices before it, and last the dimensions that remain. With the
    %   indicators of the random blocks and of the whole plots in ADDED (blocks
    %   first), and the fixed effects in X, these are the degrees of freedom
    %   between blocks, between whole plots and between runs. A variance can
    %   only be estimated with at least one.
    %
    %   [DF, BASIS] = errorDegreesOfFreedom(X, ADDED) also returns an
    %   orthonormal basis of all the columns together.
    %
    %   X may be rank deficient. A direction of ADDED counts when at least
    %   1e-8 of its length lies outside the columns before it.
    %
    %   See also errorStructure, fitVarianceComponents
    [U, S, ~] = svd(matrix, 'econ');
    values = diag(S);
    basis = U(:, values > max(size(matrix))*eps(max(values)));
    df = zeros(1, numel(added) + 1);
    for k = 1:numel(added)
        rest = added{k} - basis*(basis.'*added{k});
        rest = rest - basis*(basis.'*rest);
        [U, S, ~] = svd(rest, 'econ');
        U = U(:, diag(S) > 1e-8*norm(added{k}));
        df(k) = size(U, 2);
        basis = [basis, U]; %#ok<AGROW>
    end
    df(end) = size(matrix, 1) - size(basis, 2);
end
