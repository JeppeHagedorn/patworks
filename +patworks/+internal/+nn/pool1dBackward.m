function dX = pool1dBackward(dY, cache)
    %pool1dBackward - Gradient of pool1dForward with respect to its input
    %   DX = pool1dBackward(DY,CACHE) routes DY (LOUT-by-C-by-N) to the
    %   position of each window maximum (max pooling) or spreads it evenly
    %   over the window (average pooling), and adds the contributions of
    %   overlapping windows.
    outputLength = size(cache.Index, 1);
    poolSize = size(cache.Index, 2);
    channels = cache.NumChannels * cache.NumSamples;
    G = reshape(dY, outputLength, 1, channels);
    if cache.IsMax
        dWindows = zeros(outputLength, poolSize, channels);
        target = (1:outputLength).' + (cache.Position - 1) * outputLength + ...
            reshape((0:channels - 1) * (outputLength * poolSize), 1, 1, channels);
        dWindows(target) = G;
    else
        dWindows = repmat(G / poolSize, 1, poolSize, 1);
    end
    scatterMatrix = sparse(cache.Index(:), (1:outputLength * poolSize).', 1, ...
        cache.InputLength, outputLength * poolSize);
    dX = reshape(full(scatterMatrix * reshape(dWindows, outputLength * poolSize, channels)), ...
        cache.InputLength, cache.NumChannels, cache.NumSamples);
end
