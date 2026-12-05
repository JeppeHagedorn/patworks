function [left, singular, right] = svdParts(A)
    %svdParts - Return the NumPy and SciPy economy-SVD dimensions
    [left, singularMatrix, right] = svd(A, 'econ');
    count = min(size(A));
    left = left(:, 1:count);
    right = right(:, 1:count);
    singular = diag(singularMatrix);
    singular = singular(1:count);
end
