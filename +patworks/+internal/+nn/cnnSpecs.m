function specs = cnnSpecs(filters, kernelSizes, poolSizes, pooling, globalPooling, denseSizes, ...
        activation, batchNorm, dropout, numOutputs)
    %cnnSpecs - Layer specifications of the CNN1D networks
    %   SPECS = cnnSpecs(FILTERS,KERNELS,POOLS,POOLING,GLOBALPOOLING,DENSE,
    %   ACTIVATION,BATCHNORM,DROPOUT,Q) returns convolution blocks
    %   (convBlocks; scalar KERNELS and POOLS apply to every block), then
    %   global average pooling or flatten, dense blocks (denseBlocks) and a
    %   linear dense output layer of Q units.
    blocks = numel(filters);
    kernelSizes = kernelSizes .* ones(1, blocks);
    poolSizes = poolSizes .* ones(1, blocks);
    specs = patworks.internal.nn.convBlocks(filters, kernelSizes, poolSizes, pooling, activation, batchNorm);
    if globalPooling
        specs{end + 1} = struct('Type', "globalavgpool1d");
    else
        specs{end + 1} = struct('Type', "flatten");
    end
    specs = [specs, patworks.internal.nn.denseBlocks(denseSizes, activation, batchNorm, dropout), ...
        {struct('Type', "dense", 'Units', numOutputs, 'Init', "glorot")}];
end
