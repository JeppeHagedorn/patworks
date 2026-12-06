function specs = convBlocks(filters, kernelSizes, poolSizes, pooling, activation, batchNorm)
    %convBlocks - Layer specifications of the convolution blocks of CNN1D
    %   SPECS = convBlocks(FILTERS,KERNELS,POOLS,POOLING,ACTIVATION,BATCHNORM)
    %   returns, for block i, conv1d (FILTERS(i) filters of size
    %   KERNELS(i), stride 1, "same" padding) -> batch normalisation (when
    %   BATCHNORM) -> ACTIVATION -> POOLING ("max" or "average") pooling of
    %   size and stride POOLS(i) (left out when POOLS(i) is 1).
    specs = cell(1, 0);
    scheme = patworks.internal.nn.weightInit(activation);
    poolType = "maxpool1d";
    if pooling == "average"
        poolType = "avgpool1d";
    end
    for i = 1:numel(filters)
        specs{end + 1} = struct('Type', "conv1d", 'NumFilters', filters(i), ...
            'KernelSize', kernelSizes(i), 'Stride', 1, 'Dilation', 1, 'Padding', "same", 'Init', scheme); %#ok<AGROW>
        if batchNorm
            specs{end + 1} = struct('Type', "batchnorm"); %#ok<AGROW>
        end
        specs{end + 1} = struct('Type', "activation", 'Function', activation); %#ok<AGROW>
        if poolSizes(i) > 1
            specs{end + 1} = struct('Type', poolType, 'PoolSize', poolSizes(i), 'Stride', poolSizes(i)); %#ok<AGROW>
        end
    end
end
