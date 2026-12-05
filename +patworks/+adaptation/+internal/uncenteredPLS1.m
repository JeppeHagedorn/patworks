function coefficients = uncenteredPLS1(X, y, count, scale)
    %uncenteredPLS1 - Through-origin NIPALS PLS1 regression coefficients
    %   B = uncenteredPLS1(X,Y,K,SCALE) fits Y ~ X*B with at most K PLS
    %   components and no intercept: neither block is centered. With SCALE
    %   true, columns of X are divided by their root mean square (columns
    %   with zero RMS keep unit scale) and B is returned in original units.
    %   Extraction stops early when the residual covariance vanishes.
    width = size(X, 2);
    if scale
        divisor = sqrt(mean(X.^2, 1));
        divisor(divisor == 0) = 1;
    else
        divisor = ones(1, width);
    end
    residualX = X ./ divisor;
    residualY = y;
    weights = zeros(width, count);
    loadings = zeros(width, count);
    inner = zeros(count, 1);
    tolerance = max(size(X))*eps*norm(residualX, 'fro')*norm(residualY);
    used = 0;
    for component = 1:count
        weight = residualX.'*residualY;
        weightNorm = norm(weight);
        if weightNorm <= tolerance
            break
        end
        weight = weight/weightNorm;
        score = residualX*weight;
        scoreSquare = score.'*score;
        if scoreSquare <= 0
            break
        end
        loading = (residualX.'*score)/scoreSquare;
        coefficient = (residualY.'*score)/scoreSquare;
        residualX = residualX - score*loading.';
        residualY = residualY - score*coefficient;
        used = component;
        weights(:, component) = weight;
        loadings(:, component) = loading;
        inner(component) = coefficient;
    end
    if used == 0
        coefficients = zeros(width, 1);
        return
    end
    weights = weights(:, 1:used);
    gram = loadings(:, 1:used).'*weights;
    if rcond(gram) > 1e-12
        coefficients = weights*(gram\inner(1:used));
    else
        coefficients = weights*(pinv(gram)*inner(1:used));
    end
    coefficients = coefficients ./ divisor.';
end
