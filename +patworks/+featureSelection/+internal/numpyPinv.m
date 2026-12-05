function inverse = numpyPinv(A)
    %numpyPinv - Match numpy.linalg.pinv's default relative cutoff
    [left,diagonal,right] = svd(A,'econ');
    singular = diag(diagonal);
    count = numel(singular);
    left = left(:,1:count);
    right = right(:,1:count);
    keep = singular > 1e-15*max(singular);
    if ~any(keep)
        inverse = zeros(size(A,2),size(A,1));
        return
    end
    inverse = (right(:,keep)./singular(keep).')*left(:,keep).';
end
