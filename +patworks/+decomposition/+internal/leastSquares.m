function coefficients = leastSquares(A, B)
    %leastSquares - Match minimum-norm lstsq with rcond=None
    [left, singular, right] = patworks.decomposition.internal.svdParts(A);
    tolerance = eps * max(size(A)) * max(singular);
    keep = singular > tolerance;
    if ~any(keep)
        coefficients = zeros(size(A,2),size(B,2));
        return
    end
    coefficients = right(:, keep) * ...
        ((left(:, keep).' * B) ./ singular(keep));
end
