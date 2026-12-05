function [left, singular, right] = thinSvd(X)
    %thinSvd - Return the NumPy economy-SVD dimensions for wide matrices
    [left, diagonal, right] = svd(X, 'econ');
    count = min(size(X));
    left = left(:, 1:count);
    right = right(:, 1:count);
    singular = diag(diagonal);
    singular = singular(1:count);
end
