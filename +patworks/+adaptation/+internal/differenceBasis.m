function [basis, singular] = differenceBasis(D, count)
    %differenceBasis - Leading right singular vectors of a difference matrix
    %   [BASIS,S] = differenceBasis(D,K) returns at most K orthonormal
    %   spectral directions (columns of BASIS) spanning the rows of the
    %   uncentered difference matrix D, and their singular values S.
    %   Directions whose singular value does not exceed the larger of the
    %   rounding-level rank tolerance and 1e-12 times the largest singular
    %   value are dropped, so BASIS can have fewer than K columns.
    width = size(D, 2);
    basis = zeros(width, 0);
    singular = zeros(0, 1);
    if isempty(D) || ~any(D, 'all')
        return
    end
    [~, values, right] = patworks.adaptation.internal.thinSvd(D);
    tolerance = max(max(size(D))*eps(values(1)), 1e-12*values(1));
    keep = min(count, nnz(values > tolerance));
    basis = right(:, 1:keep);
    singular = values(1:keep);
end
