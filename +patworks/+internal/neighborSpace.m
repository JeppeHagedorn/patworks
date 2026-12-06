function [geometry, Z] = neighborSpace(X, scale, distance, regularization)
    %neighborSpace - Centring, scaling and whitening of a k-NN distance space
    %   [G,Z] = neighborSpace(X,SCALE,DISTANCE,GAMMA) learns from the
    %   calibration rows X: the means, the SDs (SCALE=true; ones otherwise;
    %   a constant variable keeps 1) and, for DISTANCE="mahalanobis", the
    %   upper Cholesky factor R of the covariance of the scaled rows shrunk
    %   with shrinkCovariance (Regularization GAMMA, raised automatically
    %   until R is well conditioned). Z are the calibration rows in that
    %   space, ((X - Mean)./Scale)/R, so Euclidean distances between rows of
    %   Z are Mahalanobis distances. G has fields Mean, Scale, Whitening
    %   ([] unless Mahalanobis) and AppliedRegularization; apply it to new
    %   rows with ((X - G.Mean)./G.Scale)/G.Whitening.
    %
    %   See also patworks.internal.neighborSearch, patworks.internal.shrinkCovariance
    p = size(X, 2);
    geometry = struct('Mean', mean(X, 1), 'Scale', ones(1, p), 'Whitening', [], ...
        'AppliedRegularization', 0);
    if distance == "cosine"
        geometry.Mean = zeros(1, p);   % cosine similarity is not shift invariant
    end
    if scale
        sd = std(X, 0, 1);
        sd(sd == 0) = 1;
        geometry.Scale = sd;
    end
    Z = (X - geometry.Mean) ./ geometry.Scale;
    if distance == "mahalanobis"
        centred = Z - mean(Z, 1);
        covariance = (centred.' * centred) / max(size(Z, 1) - 1, 1);
        [geometry.Whitening, geometry.AppliedRegularization] = ...
            patworks.internal.shrinkCovariance(covariance, regularization);
        Z = Z / geometry.Whitening;
    end
end
