function [value, grad, info] = gpLogLikelihood(theta, X, y, kind, isARD)
    %gpLogLikelihood - Negative log marginal likelihood of a GP and its gradient
    %   [NLML, G, INFO] = gpLogLikelihood(THETA, X, Y, KIND, ISARD) returns
    %   -log p(Y | X, THETA) for a zero-mean Gaussian process with covariance
    %   gpKernel(KIND) plus independent noise, and its gradient G with
    %   respect to THETA = [log(L); log(SF); log(SN)] (L one value, or one
    %   per column of X when ISARD). Following Rasmussen & Williams (2006,
    %   Algorithm 2.1 and eq. 5.8-5.9):
    %       NLML = Y'*alpha/2 + sum(log(diag(R))) + n/2*log(2*pi),
    %       dNLML/dtheta_j = -trace((alpha*alpha' - inv(Ky)) * dKy/dtheta_j)/2,
    %   with Ky = K + SN^2*I = R'*R. When Cholesky fails, jitter
    %   1e-10..1e-2 times mean(diag(K)) is added (INFO.Jitter); if it still
    %   fails NLML is Inf. INFO also has R, Alpha and the hyperparameters.
    %
    %   See also gpKernel, lbfgsMinimize
    theta = theta(:);
    y = y(:);
    n = size(X, 1);
    lengthCount = numel(theta) - 2;
    lengthScale = exp(theta(1:lengthCount)).';
    signalSD = exp(theta(end - 1));
    noiseSD = exp(theta(end));
    [K, factor, scaled] = patworks.regression.internal.gpKernel(X, X, kind, lengthScale, signalSD);
    grad = zeros(size(theta));
    R = [];
    jitter = 0;
    ok = all(isfinite(K), 'all') && isfinite(noiseSD) && noiseSD > 0;
    if ok
        [R, jitter, ok] = guardedCholesky(K, noiseSD^2);
    end
    info = struct('R', R, 'Alpha', [], 'Jitter', jitter, 'LengthScale', lengthScale, ...
        'SignalSD', signalSD, 'NoiseSD', noiseSD, 'Success', ok);
    if ~ok
        value = Inf;
        grad(:) = NaN;
        info.Success = false;
        return
    end
    alpha = R \ (R.' \ y);
    info.Alpha = alpha;
    value = 0.5 * (y.' * alpha) + sum(log(diag(R))) + 0.5 * n * log(2 * pi);
    if nargout < 2
        return
    end
    inverse = R \ (R.' \ eye(n));
    W = alpha * alpha.' - inverse;
    if isARD
        for d = 1:lengthCount
            S = (scaled(:, d) - scaled(:, d).').^2;
            grad(d) = -0.5 * sum(W .* (factor .* S), 'all');
        end
    else
        squares = sum(scaled.^2, 2);
        squared = max(squares + squares.' - 2 * (scaled * scaled.'), 0);
        grad(1) = -0.5 * sum(W .* (factor .* squared), 'all');
    end
    grad(end - 1) = -0.5 * sum(W .* (2 * K), 'all');
    grad(end) = -0.5 * trace(W) * 2 * noiseSD^2;
end

function [R, jitter, ok] = guardedCholesky(K, noiseVariance)
    n = size(K, 1);
    base = K + noiseVariance * eye(n);
    base = (base + base.') / 2;
    jitter = 0;
    [R, flag] = chol(base);
    ok = flag == 0;
    reference = max(mean(diag(K)), realmin);
    level = 1e-10 * reference;
    while ~ok && level <= 1e-2 * reference
        jitter = level;
        [R, flag] = chol(base + jitter * eye(n));
        ok = flag == 0;
        level = level * 10;
    end
end
