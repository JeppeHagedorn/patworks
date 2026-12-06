function list = parameterList(net)
    %parameterList - Flat list of the trainable parameters of a network
    %   LIST = parameterList(NET) returns a struct array with fields Layer
    %   (layer index), Name (parameter field, e.g. "W") and Decay (1 for
    %   weights W, which weight decay shrinks; 0 for biases and batch
    %   normalisation parameters). The optimiser and the Deep Learning
    %   Toolbox backend loop over it, so neither inspects layer structs in
    %   the training loop.
    list = struct('Layer', {}, 'Name', {}, 'Decay', {});
    for k = 1:numel(net.Layers)
        names = string(fieldnames(net.Layers{k}.Params)).';
        for name = names
            list(end + 1) = struct('Layer', k, 'Name', name, 'Decay', double(name == "W")); %#ok<AGROW>
        end
    end
end
