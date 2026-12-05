function inverse = pseudoInverse(A)
    %pseudoInverse - Match scipy.linalg.pinv's default singular-value cutoff
    [left, singular, right] = patworks.decomposition.internal.svdParts(A);
    tolerance = eps * max(size(A)) * max(singular);
    keep = singular > tolerance;
    if ~any(keep)
        inverse = zeros(size(A,2),size(A,1));
        return
    end
    inverse = (right(:, keep) ./ singular(keep).') * left(:, keep).';
end
