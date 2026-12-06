function [Y, cache] = conv1dForward(X, W, b, stride, dilation, padLeft, padRight)
    %conv1dForward - 1-D convolution of a mini-batch by im2col and one product
    %   [Y,CACHE] = conv1dForward(X,W,B,STRIDE,DILATION,PL,PR) convolves X
    %   (L-by-C-by-N: length, channels, samples) with the filters W
    %   (K-by-C-by-F) and adds the bias B (1-by-F), after PL and PR zeros
    %   at the start and end of the axis. As in deep-learning libraries the
    %   filter is not flipped (cross-correlation):
    %       Y(t,f,n) = B(f) + sum_{k,c} W(k,c,f) * Xp((t-1)*STRIDE+(k-1)*DILATION+1, c, n)
    %   Y is LOUT-by-F-by-N. The windows of all samples are gathered into
    %   one (LOUT*N)-by-(K*C) matrix, so the whole mini-batch is a single
    %   matrix product; CACHE keeps it for conv1dBackward.
    L = size(X, 1);
    C = size(X, 2);
    N = size(X, 3);
    K = size(W, 1);
    F = size(W, 3);
    if padLeft + padRight > 0
        X = cat(1, zeros(padLeft, C, N, 'like', X), X, zeros(padRight, C, N, 'like', X));
    end
    paddedLength = L + padLeft + padRight;
    outputLength = floor((paddedLength - (K - 1) * dilation - 1) / stride) + 1;
    index = (0:outputLength - 1).' * stride + (0:K - 1) * dilation + 1;   % LOUT-by-K
    cols = reshape(X(index(:), :, :), outputLength, K, C, N);
    cols = reshape(permute(cols, [1 4 2 3]), outputLength * N, K * C);
    Z = cols * reshape(W, K * C, F) + b;
    Y = permute(reshape(Z, outputLength, N, F), [1 3 2]);
    if nargout > 1
        cache = struct('Cols', cols, 'Index', index, 'InputLength', L, ...
            'PaddedLength', paddedLength, 'PadLeft', padLeft, 'NumChannels', C, 'NumSamples', N);
    end
end
