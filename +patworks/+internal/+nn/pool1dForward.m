function [Y, cache] = pool1dForward(X, poolSize, stride, isMax)
    %pool1dForward - Max or average pooling along the axis of a mini-batch
    %   [Y,CACHE] = pool1dForward(X,P,STRIDE,ISMAX) pools X (L-by-C-by-N)
    %   over windows of P positions taken every STRIDE positions, without
    %   padding: Y is LOUT-by-C-by-N with LOUT = floor((L-P)/STRIDE)+1.
    %   ISMAX true takes the largest value of each window (the first on
    %   ties), false the mean. Works on numeric arrays and dlarray.
    L = size(X, 1);
    C = size(X, 2);
    N = size(X, 3);
    outputLength = floor((L - poolSize) / stride) + 1;
    index = (0:outputLength - 1).' * stride + (1:poolSize);   % LOUT-by-P
    windows = reshape(X(index(:), :, :), outputLength, poolSize, C * N);
    position = [];
    if isMax
        if nargout > 1
            [Y, position] = max(windows, [], 2);
        else
            Y = max(windows, [], 2);
        end
    else
        Y = mean(windows, 2);
    end
    Y = reshape(Y, outputLength, C, N);
    if nargout > 1
        cache = struct('Index', index, 'Position', position, 'IsMax', isMax, ...
            'InputLength', L, 'NumChannels', C, 'NumSamples', N);
    end
end
