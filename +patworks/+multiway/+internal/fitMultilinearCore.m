function [core, residualSS] = fitMultilinearCore(Xc, scores, weights, sizes, sampleMode)
    %fitMultilinearCore - Least-squares Tucker core for multilinear PLS factors
    %   [G, RSS] = fitMultilinearCore(XC, T, W, SIZES, SAMPLEMODE) fits the
    %   improved multilinear PLS model of X (Bro, Smilde & de Jong, 2001).
    %   XC is the centred N-by-P unfolding of a tensor with mode lengths
    %   SIZES whose samples lie along SAMPLEMODE, T holds the N-by-A scores
    %   and W the 1-by-D cell of feature-mode weights in original mode order.
    %   With the scores and weights fixed, the least-squares Tucker core is
    %   G = XC x_sample pinv(T) x_1 pinv(W{1}) ... x_D pinv(W{D}), an A-by-...-by-A
    %   array in original mode order, instead of the superdiagonal core
    %   implied by sequential rank-one deflation.
    %
    %   RSS(a) is the residual sum of squares of XC after least-squares
    %   approximation by the first a components (the orthogonal projection
    %   onto their score and mode-weight subspaces). It is evaluated from
    %   projected norms without forming residual tensors.
    %
    %   References:
    %   Bro, R., Smilde, A.K. & de Jong, S. (2001) On the difference between
    %       low-rank and subspace approximation: improved model for
    %       multi-linear PLS regression. Chemometr. Intell. Lab. Syst. 58, 3-13.
    %   Bro, R. (1996) Multiway calibration. Multilinear PLS.
    %       J. Chemometrics 10, 47-61.
    %
    %   See also patworks.multiway.internal.fitMultilinearPLS,
    %   patworks.multiway.internal.TensorOps

    count = numel(sizes);
    components = size(scores, 2);
    others = setdiff(1:count, sampleMode, 'stable');
    residualSS = zeros(1, components);
    if components == 0
        core = [];
        return
    end
    sizes(sampleMode) = size(Xc, 1);

    % Core: contract the sample mode first, which shrinks the largest mode
    dims = sizes;
    dims(sampleMode) = components;
    core = patworks.multiway.internal.TensorOps.fold(pinv(scores) * Xc, dims, sampleMode);
    for index = 1:numel(others)
        [core, dims] = patworks.multiway.internal.TensorOps.modeProduct( ...
            core, pinv(weights{index}), others(index), dims);
    end

    total = sum(Xc.^2, 'all');
    for component = 1:components
        basis = orthonormalBasis(scores(:, 1:component));
        dims = sizes;
        dims(sampleMode) = size(basis, 2);
        projected = patworks.multiway.internal.TensorOps.fold(basis.' * Xc, dims, sampleMode);
        for index = 1:numel(others)
            modeBasis = orthonormalBasis(weights{index}(:, 1:component));
            [projected, dims] = patworks.multiway.internal.TensorOps.modeProduct( ...
                projected, modeBasis.', others(index), dims);
        end
        residualSS(component) = max(total - sum(projected.^2, 'all'), 0);
    end
end

function basis = orthonormalBasis(matrix)
    [left, singular, ~] = svd(matrix, 'econ');
    values = diag(singular);
    if isempty(values) || ~(values(1) > 0)
        basis = zeros(size(matrix, 1), 0);
        return
    end
    kept = sum(values > max(size(matrix)) * eps(values(1)));
    basis = left(:, 1:kept);
end
