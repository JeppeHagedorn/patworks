function inverse = relativePinv(matrix)
    %relativePinv - Match NumPy's pinv with rcond equal to machine epsilon
    [left,singular,right] = svd(matrix,'econ');
    values = diag(singular);
    right = right(:,1:numel(values));
    left = left(:,1:numel(values));
    tolerance = eps(cast(1,'like',matrix))*max(values);
    keep = values > tolerance;
    if ~any(keep)
        inverse = zeros(size(matrix,2),size(matrix,1),'like',matrix);
        return
    end
    inverse = (right(:,keep)./values(keep).')*left(:,keep).';
end
