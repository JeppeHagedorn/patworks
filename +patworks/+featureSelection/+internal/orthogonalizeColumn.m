function [v, vNorm, needsRefresh] = orthogonalizeColumn(X, column, basis, trackedNormSq, initialNorm, minRelNorm)
    %orthogonalizeColumn - Reorthogonalize column against basis with drift guard
    v = X(:, column);
    if ~isempty(basis)
        v = v - basis * (basis.' * v);
        v = v - basis * (basis.' * v);
    end
    vNorm = norm(v);
    if isempty(basis)
        needsRefresh = false;
        return
    end
    drift = abs(sqrt(max(trackedNormSq, 0)) - vNorm) > 1e-6 * initialNorm;
    tooSmall = minRelNorm >= 0 && vNorm <= minRelNorm * initialNorm;
    needsRefresh = tooSmall || drift;
end
