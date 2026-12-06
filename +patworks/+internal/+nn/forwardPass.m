function [Y, stats, caches] = forwardPass(net, X, training, masks, params, useDlconv)
    %forwardPass - Forward pass of a network on a mini-batch
    %   Y = forwardPass(NET,X) returns the network output for the rows of X
    %   (N-by-P; for networks with an axis, each row holds the L positions
    %   of channel 1, then channel 2, ...) in inference mode: batch
    %   normalisation uses its running statistics and dropout is off.
    %
    %   [Y,STATS,CACHES] = forwardPass(NET,X,TRAINING,MASKS) with TRAINING true
    %   normalises with the mini-batch statistics (returned per layer in
    %   STATS: Mean, Variance (1/m), Count) and multiplies dropout layers by
    %   MASKS{k} (drawMasks). CACHES, requested only by the native backend,
    %   holds what backward needs.
    %
    %   forwardPass(NET,X,TRAINING,MASKS,PARAMS,USEDLCONV) takes the weights from
    %   PARAMS (a cell of per-layer structs, e.g. dlarray copies) instead of
    %   NET, and with USEDLCONV true computes convolutions with dlconv. Every
    %   other operation is written so that it runs on numeric arrays and on
    %   dlarray alike; this is how the Deep Learning Toolbox backend
    %   evaluates exactly the same network function.
    %
    %   Layouts: feature layers work on N-by-F matrices, axis layers on
    %   L-by-C-by-N arrays (positions, channels, samples). "flatten" and
    %   "unflatten" convert between the two; a network that ends in an axis
    %   layer returns the L-by-C-by-N array.
    if nargin < 3
        training = false;
    end
    if nargin < 4 || isempty(masks)
        masks = cell(1, numel(net.Layers));
    end
    if nargin < 5 || isempty(params)
        params = cellfun(@(layer) layer.Params, net.Layers, 'UniformOutput', false);
    end
    if nargin < 6
        useDlconv = false;
    end
    keep = nargout > 2;
    numLayers = numel(net.Layers);
    stats = cell(1, numLayers);
    caches = cell(1, numLayers);
    N = size(X, 1);
    if numel(net.InputShape) == 2
        X = reshape(permute(X, [2 1]), net.InputShape(1), net.InputShape(2), N);
    end
    for k = 1:numLayers
        layer = net.Layers{k};
        P = params{k};
        switch layer.Type
            case "dense"
                if keep
                    caches{k} = X;
                end
                X = X * P.W + P.b;
            case "conv1d"
                if useDlconv
                    X = dlconv(X, P.W, P.b(:), 'DataFormat', 'SCB', 'Stride', layer.Stride, ...
                        'DilationFactor', layer.Dilation, 'Padding', [layer.PadLeft; layer.PadRight]);
                elseif keep
                    [X, caches{k}] = patworks.internal.nn.conv1dForward(X, P.W, P.b, ...
                        layer.Stride, layer.Dilation, layer.PadLeft, layer.PadRight);
                else
                    X = patworks.internal.nn.conv1dForward(X, P.W, P.b, ...
                        layer.Stride, layer.Dilation, layer.PadLeft, layer.PadRight);
                end
            case {"maxpool1d", "avgpool1d"}
                isMax = layer.Type == "maxpool1d";
                if keep
                    [X, caches{k}] = patworks.internal.nn.pool1dForward(X, layer.PoolSize, layer.Stride, isMax);
                else
                    X = patworks.internal.nn.pool1dForward(X, layer.PoolSize, layer.Stride, isMax);
                end
            case "globalavgpool1d"
                X = permute(reshape(mean(X, 1), layer.InputShape(2), N), [2 1]);
            case "flatten"
                if numel(layer.InputShape) == 2
                    X = permute(reshape(X, prod(layer.InputShape), N), [2 1]);
                end
            case "unflatten"
                X = reshape(permute(X, [2 1]), layer.Shape(1), layer.Shape(2), N);
            case "upsample1d"
                X = patworks.internal.nn.upsample1dForward(X, layer.Index, layer.Weight);
            case "batchnorm"
                sequence = numel(layer.InputShape) == 2;
                if sequence
                    L = layer.InputShape(1);
                    C = layer.InputShape(2);
                    M = reshape(permute(X, [1 3 2]), L * N, C);
                else
                    M = X;
                end
                if training
                    mu = mean(M, 1);
                    centred = M - mu;
                    variance = mean(centred.^2, 1);
                    stats{k} = struct('Mean', mu, 'Variance', variance, 'Count', size(M, 1));
                else
                    centred = M - layer.State.Mean;
                    variance = layer.State.Variance;
                end
                invSD = 1 ./ sqrt(variance + layer.Epsilon);
                normalised = centred .* invSD;
                M = P.Gamma .* normalised + P.Beta;
                if keep
                    caches{k} = struct('Normalised', normalised, 'InverseSD', invSD, 'Training', training);
                end
                if sequence
                    X = permute(reshape(M, L, N, C), [1 3 2]);
                else
                    X = M;
                end
            case "activation"
                before = X;
                X = patworks.internal.nn.activationForward(layer.Function, X, layer.Alpha);
                if keep
                    caches{k} = struct('Input', before, 'Output', X);
                end
            case "dropout"
                mask = [];
                if training && ~isempty(masks{k})
                    mask = masks{k};
                    X = X .* mask;
                end
                if keep
                    caches{k} = mask;
                end
            case "softmax"
                X = exp(X - max(X, [], 2));
                X = X ./ sum(X, 2);
                if keep
                    caches{k} = X;
                end
        end
    end
    Y = X;
end
