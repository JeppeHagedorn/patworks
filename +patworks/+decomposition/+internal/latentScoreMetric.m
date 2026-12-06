function [center, covariance, whitening] = latentScoreMetric(scores, degreesLost)
    %latentScoreMetric - Fit a full covariance metric for correlated scores
    if nargin < 2
        degreesLost = 1;
    end
    center = mean(scores, 1);
    centered = scores - center;
    [~, S, V] = svd(centered, 'econ');
    singular = diag(S);
    [n, k] = size(scores);
    rankCutoff = max(n, k) * eps(max(singular));
    if n <= k || numel(singular) < k || any(singular <= rankCutoff)
        error('patworks:decomposition:LatentRank', ...
            'Retained latent scores must have independent positive-variance columns.');
    end
    dof = n - degreesLost;
    variance = (singular.^2) / dof;
    if any(~isfinite(variance)) || any(variance == 0)
        error('patworks:decomposition:LatentRange', ...
            'Score covariance exceeds numeric range; rescale data.');
    end
    covariance = (V .* variance.') * V.';
    whitening = (V .* (sqrt(dof) ./ singular).') * V.';
end
