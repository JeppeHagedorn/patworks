function [loss, grads, stats] = dltGradients(net, list, X, T, weights, masks, settings)
    %dltGradients - Loss and gradients of a mini-batch by Deep Learning Toolbox
    %   [LOSS,GRADS,STATS] = dltGradients(NET,LIST,X,T,W,MASKS,SETTINGS) is
    %   the Deep Learning Toolbox counterpart of forwardPass + lossValue +
    %   backwardPass. The parameters in LIST are copied into dlarray (on the GPU
    %   when SETTINGS.UseGPU), the same forward function and loss are
    %   evaluated inside dlfeval (convolutions by dlconv) and dlgradient
    %   differentiates them automatically. Results come back as double CPU
    %   arrays in the native layout (GRADS{layer}.(name), STATS as forwardPass),
    %   so the native optimiser applies the update and the trained network
    %   never depends on the toolbox.
    useGPU = settings.UseGPU;
    params = cell(1, numel(list));
    for i = 1:numel(list)
        value = net.Layers{list(i).Layer}.Params.(list(i).Name);
        if useGPU
            value = gpuArray(value);
        end
        params{i} = dlarray(value);
    end
    if useGPU
        X = gpuArray(X);
        T = gpuArray(T);
        for k = 1:numel(masks)
            if ~isempty(masks{k})
                masks{k} = gpuArray(masks{k});
            end
        end
    end
    [lossDl, gradsDl, statsDl] = dlfeval(@modelGradients, net, list, params, dlarray(X), ...
        T, weights, masks, settings);
    loss = double(gather(extractdata(lossDl)));
    grads = repmat({struct()}, 1, numel(net.Layers));
    for i = 1:numel(list)
        grads{list(i).Layer}.(list(i).Name) = double(gather(extractdata(gradsDl{i})));
    end
    stats = cell(1, numel(statsDl));
    for k = 1:numel(statsDl)
        if ~isempty(statsDl{k})
            stats{k} = struct('Mean', toDouble(statsDl{k}.Mean), ...
                'Variance', toDouble(statsDl{k}.Variance), 'Count', statsDl{k}.Count);
        end
    end
end

function [loss, grads, stats] = modelGradients(net, list, params, X, T, weights, masks, settings)
    layerParams = cellfun(@(layer) layer.Params, net.Layers, 'UniformOutput', false);
    for i = 1:numel(list)
        layerParams{list(i).Layer}.(list(i).Name) = params{i};
    end
    [Y, stats] = patworks.internal.nn.forwardPass(net, X, true, masks, layerParams, true);
    loss = patworks.internal.nn.lossValue(settings.Loss, Y, T, weights, settings.Delta);
    grads = cell(1, numel(params));
    [grads{:}] = dlgradient(loss, params{:});
end

function value = toDouble(value)
    if isa(value, 'dlarray')
        value = extractdata(value);
    end
    value = double(gather(value));
end
