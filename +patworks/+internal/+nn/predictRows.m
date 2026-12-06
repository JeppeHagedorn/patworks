function Y = predictRows(net, X)
    %predictRows - Inference-mode network output, in blocks of rows
    %   Y = predictRows(NET,X) returns forwardPass(NET,X) for all rows of X,
    %   computed in blocks so that the convolution windows of a large set
    %   of spectra never have to be held in memory at once.
    n = size(X, 1);
    if numel(net.InputShape) == 2
        block = 256;
    else
        block = 8192;
    end
    if n <= block
        Y = patworks.internal.nn.forwardPass(net, X);
        return
    end
    Y = zeros(n, prod(net.OutputShape));
    for first = 1:block:n
        rows = first:min(n, first + block - 1);
        Y(rows, :) = patworks.internal.nn.forwardPass(net, X(rows, :));
    end
end
