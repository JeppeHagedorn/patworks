function r = centeredRank(X)
    %centeredRank - Numerical rank of the column-mean-centred matrix
    %   R = centeredRank(X) counts singular values of X - mean(X,1) above
    %   max(size(X)) * eps(largest singular value), the tolerance also used
    %   by patworks.internal.robust.robpca for its affine-span reduction.
    %
    %   See also patworks.internal.robust.robpca
    values = svd(X - mean(X, 1));
    if isempty(values) || values(1) <= 0
        r = 0;
    else
        r = nnz(values > max(size(X)) * eps(values(1)));
    end
end
