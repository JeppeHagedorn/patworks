function [normalized, meanX, scaleX] = embeddingNormalize(X, standardize)
    %embeddingNormalize - Center and optionally standardize embedding inputs
    meanX = mean(X, 1);
    scaleX = ones(1, size(X, 2));
    if standardize
        scaleX = patworks.internal.columnSD(X);
    end
    if any(~isfinite(meanX)) || any(~isfinite(scaleX))
        error('patworks:decomposition:EmbeddingScale', ...
            'Predictor centering or scaling overflowed; rescale the feature units.');
    end
    normalized = (X - meanX) ./ scaleX;
end
