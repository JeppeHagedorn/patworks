function [dX, grads] = backwardPass(net, caches, dY)
    %backwardPass - Backpropagate an output gradient through the network
    %   [DX,GRADS] = backwardPass(NET,CACHES,DY) takes CACHES from
    %   [~,~,CACHES] = forwardPass(NET,X,...) and DY = dLOSS/dY, the gradient of
    %   a scalar loss with respect to the network output, and returns
    %   GRADS{k}, a struct with the gradient of every parameter of layer k
    %   (dense and conv1d: W, b; batchnorm: Gamma, Beta; others: no
    %   fields), and DX, the gradient with respect to the input rows X.
    %   Batch normalisation in training mode backpropagates through the
    %   mini-batch mean and variance (Ioffe & Szegedy 2015); in inference
    %   mode the statistics are constants.
    numLayers = numel(net.Layers);
    grads = repmat({struct()}, 1, numLayers);
    for k = numLayers:-1:1
        layer = net.Layers{k};
        P = layer.Params;
        switch layer.Type
            case "dense"
                before = caches{k};
                grads{k} = struct('W', before.' * dY, 'b', sum(dY, 1));
                dY = dY * P.W.';
            case "conv1d"
                [dY, gW, gb] = patworks.internal.nn.conv1dBackward(dY, P.W, caches{k});
                grads{k} = struct('W', gW, 'b', gb);
            case {"maxpool1d", "avgpool1d"}
                dY = patworks.internal.nn.pool1dBackward(dY, caches{k});
            case "globalavgpool1d"
                L = layer.InputShape(1);
                C = layer.InputShape(2);
                N = size(dY, 1);
                dY = repmat(reshape(dY.', 1, C, N), L, 1, 1) / L;
            case "flatten"
                if numel(layer.InputShape) == 2
                    N = size(dY, 1);
                    dY = reshape(dY.', layer.InputShape(1), layer.InputShape(2), N);
                end
            case "unflatten"
                N = size(dY, 3);
                dY = reshape(dY, prod(layer.Shape), N).';
            case "upsample1d"
                dY = patworks.internal.nn.upsample1dBackward(dY, layer.Index, layer.Weight, layer.InputShape(1));
            case "batchnorm"
                cache = caches{k};
                sequence = numel(layer.InputShape) == 2;
                if sequence
                    L = layer.InputShape(1);
                    C = layer.InputShape(2);
                    N = size(dY, 3);
                    G = reshape(permute(dY, [1 3 2]), L * N, C);
                else
                    G = dY;
                end
                normalised = cache.Normalised;
                grads{k} = struct('Gamma', sum(G .* normalised, 1), 'Beta', sum(G, 1));
                dNormalised = G .* P.Gamma;
                if cache.Training
                    m = size(G, 1);
                    G = (cache.InverseSD / m) .* (m * dNormalised - sum(dNormalised, 1) - ...
                        normalised .* sum(dNormalised .* normalised, 1));
                else
                    G = dNormalised .* cache.InverseSD;
                end
                if sequence
                    dY = permute(reshape(G, L, N, C), [1 3 2]);
                else
                    dY = G;
                end
            case "activation"
                cache = caches{k};
                dY = patworks.internal.nn.activationBackward(layer.Function, dY, ...
                    cache.Input, cache.Output, layer.Alpha);
            case "dropout"
                if ~isempty(caches{k})
                    dY = dY .* caches{k};
                end
            case "softmax"
                S = caches{k};
                dY = S .* (dY - sum(dY .* S, 2));
        end
    end
    if numel(net.InputShape) == 2
        N = size(dY, 3);
        dY = reshape(dY, prod(net.InputShape), N).';
    end
    dX = dY;
end
