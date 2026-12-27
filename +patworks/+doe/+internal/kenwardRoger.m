function fit = kenwardRoger(X, y, Z, theta)
    %kenwardRoger - Generalised least squares with Kenward-Roger covariance
    %   FIT = kenwardRoger(X, Y, Z, THETA) estimates the coefficients of
    %       y = X*b + Z{1}*u1 + Z{2}*u2 + ... ,   uk ~ N(0, THETA(k))
    %   for known variances. The last matrix in the cell row Z is the identity,
    %   for the run-to-run error, and its variance must be positive. X has full
    %   column rank. mixedContrast and mixedContrastTest turn FIT into standard
    %   errors, degrees of freedom and F tests.
    %
    %   With V the covariance of y, V = L*L' and L\X = Q*R, all matrices of FIT
    %   refer to the rotated coefficients R*b, whose covariance is the identity.
    %   Then no small number is the difference of large ones, also when the
    %   columns of X are nearly dependent. Result:
    %       Coefficients - b
    %       R            - inv(R'*R) is the covariance Phi of b at known variances
    %       Slope        - page k is the derivative of Phi with respect to
    %                      THETA(k), in the rotated coefficients
    %       Adjusted     - the Kenward-Roger covariance of b, which allows for
    %                      the estimation of THETA, in the rotated coefficients
    %       W            - covariance of the REML estimates of THETA, the
    %                      inverse of their expected information
    %       Score        - y'*P*Z{k}*Z{k}'*P*y, where P is inv(V) without the
    %                      part explained by X; Fisher scoring steps to
    %                      W*Score/2
    %       Theta        - THETA
    %
    %   V is linear in THETA, so the term of the paper with second derivatives
    %   of V is zero.
    %
    %   References:
    %       Kenward, M.G. and Roger, J.H. (1997). Small sample inference for
    %         fixed effects from restricted maximum likelihood. Biometrics 53,
    %         983-997.
    %
    %   See also fitVarianceComponents, mixedContrast, mixedContrastTest
    [n, p] = size(X);
    parts = numel(Z);
    V = zeros(n);
    for k = 1:parts
        V = V + theta(k)*(Z{k}*Z{k}.');
    end
    L = chol(V, 'lower');
    [Q, R] = qr(L\X, 0);
    response = L\y;

    explained = cell(1, parts);     % Q'*(L\Z{k})
    outside = cell(1, parts);       % the rest of L\Z{k}, orthogonal to Q
    slope = zeros(p, p, parts);
    score = zeros(parts, 1);
    for k = 1:parts
        whitened = L\Z{k};
        explained{k} = Q.'*whitened;
        outside{k} = whitened - Q*explained{k};
        slope(:, :, k) = explained{k}*explained{k}.';
        score(k) = sum((outside{k}.'*response).^2);
    end
    information = zeros(parts);
    shared = cell(parts);
    for i = 1:parts
        for j = 1:parts
            shared{i, j} = outside{i}.'*outside{j};
            information(i, j) = sum(shared{i, j}.^2, 'all')/2;
        end
    end
    % Scaled to a unit diagonal: the variances can differ by many powers of ten.
    scale = 1./sqrt(diag(information));
    scale = scale*scale.';
    W = scale.*((information.*scale)\eye(parts));
    W = (W + W.')/2;

    correction = zeros(p);
    for i = 1:parts
        for j = 1:parts
            correction = correction + W(i, j)*(explained{i}*shared{i, j}*explained{j}.');
        end
    end
    fit = struct('Coefficients', R\(Q.'*response), 'R', R, 'Slope', slope, ...
        'Adjusted', eye(p) + correction + correction.', 'W', W, 'Score', score, ...
        'Theta', reshape(theta, 1, []));
end
