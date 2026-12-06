function [net, problem] = buildNetwork(specs, inputShape, stream)
    %buildNetwork - Build a network from layer specifications and draw its weights
    %   [NET,PROBLEM] = buildNetwork(SPECS,INPUTSHAPE,STREAM) returns the
    %   network struct used by forwardPass, backwardPass and trainLoop. SPECS is a cell
    %   array of layer structs with a Type field and its settings:
    %       "dense"           Units, Init ("he" or "glorot")
    %       "conv1d"          NumFilters, KernelSize, Stride (1), Dilation (1),
    %                         Padding ("same" or "valid"), Init
    %       "maxpool1d", "avgpool1d"  PoolSize, Stride (PoolSize)
    %       "globalavgpool1d" mean over the axis
    %       "flatten"         axis-by-channel maps to one feature row
    %       "unflatten"       Shape [L C]: feature rows to L positions of C
    %                         channels (the inverse of "flatten")
    %       "upsample1d"      OutputLength, Method ("linear" or "nearest"):
    %                         resize the axis (upsample1dGeometry)
    %       "batchnorm"       Epsilon (1e-5), Momentum (0.1)
    %       "activation"      Function, Alpha (0.01 leakyrelu, 1 elu)
    %       "dropout"         Rate
    %       "softmax"         softmax over the features of each row
    %   INPUTSHAPE is P (feature rows) or [L C] (L positions, C channels;
    %   network inputs are then rows with the L positions of channel 1,
    %   then channel 2, ...). Shapes are propagated layer by layer; each
    %   layer struct gets InputShape, OutputShape, Params and State.
    %
    %   Weights: He normal, N(0, 2/fanIn) (He et al. 2015), for layers
    %   followed by relu-type activations, Glorot uniform,
    %   U(-a,a) with a = sqrt(6/(fanIn+fanOut)) (Glorot & Bengio 2010),
    %   otherwise; biases zero; batch normalisation scale 1 and shift 0,
    %   running mean 0 and variance 1. Draws come from STREAM in layer
    %   order. PROBLEM is "" or a message when the shapes do not fit (the
    %   caller raises it with its own identifier).
    net = struct('InputShape', inputShape, 'Layers', {cell(1, numel(specs))}, ...
        'OutputShape', inputShape);
    problem = "";
    shape = inputShape;
    for k = 1:numel(specs)
        layer = specs{k};
        layer.InputShape = shape;
        layer.Params = struct();
        layer.State = struct();
        sequence = numel(shape) == 2;
        switch layer.Type
            case "dense"
                if sequence
                    problem = "A dense layer needs a flatten or global pooling layer before it.";
                    return
                end
                layer.Params.W = drawWeights(layer.Init, [shape, layer.Units], shape, layer.Units, stream);
                layer.Params.b = zeros(1, layer.Units);
                shape = layer.Units;
            case "conv1d"
                if ~sequence
                    problem = "A convolution layer needs an input with an axis.";
                    return
                end
                layer = withDefault(layer, 'Stride', 1);
                layer = withDefault(layer, 'Dilation', 1);
                layer = withDefault(layer, 'Padding', "same");
                [outputLength, padLeft, padRight] = patworks.internal.nn.conv1dGeometry( ...
                    shape(1), layer.KernelSize, layer.Stride, layer.Dilation, layer.Padding);
                if outputLength < 1
                    problem = sprintf(['The axis has %d positions at convolution layer %d, ' ...
                        'too few for kernel size %d; use smaller KernelSizes or PoolSizes, or fewer blocks.'], ...
                        shape(1), k, layer.KernelSize);
                    return
                end
                K = layer.KernelSize;
                C = shape(2);
                F = layer.NumFilters;
                layer.Params.W = drawWeights(layer.Init, [K, C, F], K * C, K * F, stream);
                layer.Params.b = zeros(1, F);
                layer.PadLeft = padLeft;
                layer.PadRight = padRight;
                shape = [outputLength, F];
            case {"maxpool1d", "avgpool1d"}
                if ~sequence
                    problem = "A pooling layer needs an input with an axis.";
                    return
                end
                layer = withDefault(layer, 'Stride', layer.PoolSize);
                if shape(1) < layer.PoolSize
                    problem = sprintf(['The axis has %d positions at pooling layer %d, fewer than ' ...
                        'the pool size %d; use smaller PoolSizes or fewer blocks.'], ...
                        shape(1), k, layer.PoolSize);
                    return
                end
                shape = [floor((shape(1) - layer.PoolSize) / layer.Stride) + 1, shape(2)];
            case "globalavgpool1d"
                if ~sequence
                    problem = "Global pooling needs an input with an axis.";
                    return
                end
                shape = shape(2);
            case "flatten"
                shape = prod(shape);
            case "unflatten"
                if sequence || prod(layer.Shape) ~= shape
                    problem = sprintf('An unflatten layer to %d positions of %d channels needs %d features.', ...
                        layer.Shape(1), layer.Shape(2), prod(layer.Shape));
                    return
                end
                shape = reshape(layer.Shape, 1, 2);
            case "upsample1d"
                if ~sequence
                    problem = "An upsampling layer needs an input with an axis.";
                    return
                end
                layer = withDefault(layer, 'Method', "linear");
                [layer.Index, layer.Weight] = patworks.internal.nn.upsample1dGeometry( ...
                    shape(1), layer.OutputLength, layer.Method);
                shape = [layer.OutputLength, shape(2)];
            case "batchnorm"
                layer = withDefault(layer, 'Epsilon', 1e-5);
                layer = withDefault(layer, 'Momentum', 0.1);
                C = shape(end);
                layer.Params.Gamma = ones(1, C);
                layer.Params.Beta = zeros(1, C);
                layer.State.Mean = zeros(1, C);
                layer.State.Variance = ones(1, C);
            case "activation"
                alpha = 0;
                if layer.Function == "leakyrelu"
                    alpha = 0.01;
                elseif layer.Function == "elu"
                    alpha = 1;
                end
                layer = withDefault(layer, 'Alpha', alpha);
            case "dropout"
                % no parameters; masks are drawn per mini-batch (drawMasks)
            case "softmax"
                % no parameters
        end
        layer.OutputShape = shape;
        net.Layers{k} = layer;
    end
    net.OutputShape = shape;
end

function W = drawWeights(scheme, sz, fanIn, fanOut, stream)
    if scheme == "he"
        W = randn(stream, sz) * sqrt(2 / fanIn);
    else
        limit = sqrt(6 / (fanIn + fanOut));
        W = (2 * rand(stream, sz) - 1) * limit;
    end
end

function layer = withDefault(layer, name, value)
    if ~isfield(layer, name)
        layer.(name) = value;
    end
end
