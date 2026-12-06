function [dX, dW, db] = conv1dBackward(dY, W, cache)
    %conv1dBackward - Gradients of conv1dForward
    %   [DX,DW,DB] = conv1dBackward(DY,W,CACHE) returns the gradients of a
    %   scalar loss with respect to the input X (L-by-C-by-N), the filters W
    %   (K-by-C-by-F) and the bias (1-by-F), given DY (LOUT-by-F-by-N), the
    %   gradient with respect to the output. The window gradients are
    %   scattered back onto the axis with one sparse product (windows that
    %   overlap add up); the padded positions are dropped.
    K = size(W, 1);
    F = size(W, 3);
    C = cache.NumChannels;
    N = cache.NumSamples;
    L = cache.InputLength;
    outputLength = size(cache.Index, 1);
    G = reshape(permute(reshape(dY, outputLength, F, N), [1 3 2]), outputLength * N, F);
    dW = reshape(cache.Cols.' * G, K, C, F);
    db = sum(G, 1);
    dCols = G * reshape(W, K * C, F).';
    dCols = permute(reshape(dCols, outputLength, N, K, C), [1 3 4 2]);
    dCols = reshape(dCols, outputLength * K, C * N);
    scatterMatrix = sparse(cache.Index(:), (1:outputLength * K).', 1, cache.PaddedLength, outputLength * K);
    dXp = full(scatterMatrix * dCols);
    dX = reshape(dXp(cache.PadLeft + (1:L), :), L, C, N);
end
