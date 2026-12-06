function masks = drawMasks(net, numRows, stream)
    %drawMasks - Inverted-dropout masks of one mini-batch
    %   MASKS = drawMasks(NET,N,STREAM) returns one mask per dropout layer
    %   (empty for other layers): entries are 0 with probability RATE and
    %   1/(1-RATE) otherwise (inverted dropout; Srivastava et al. 2014), so
    %   no rescaling is needed at prediction. Masks are drawn from STREAM in
    %   layer order before the forward pass, so the native and Deep Learning
    %   Toolbox backends use identical masks.
    masks = cell(1, numel(net.Layers));
    for k = 1:numel(net.Layers)
        layer = net.Layers{k};
        if layer.Type ~= "dropout" || layer.Rate <= 0
            continue
        end
        shape = layer.InputShape;
        if numel(shape) == 2
            sz = [shape(1), shape(2), numRows];
        else
            sz = [numRows, shape];
        end
        masks{k} = (rand(stream, sz) >= layer.Rate) / (1 - layer.Rate);
    end
end
