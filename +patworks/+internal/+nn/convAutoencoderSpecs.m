function [specs, numEncoderLayers, axisLengths] = convAutoencoderSpecs(numVariables, filters, kernelSizes, ...
        poolSizes, pooling, upsampling, denseSizes, latentDimension, activation, batchNorm, dropout)
    %convAutoencoderSpecs - Layer specifications of the convolutional autoencoder
    %   [SPECS,NENC,LENGTHS] = convAutoencoderSpecs(P,FILTERS,KERNELS,POOLS,
    %   POOLING,UPSAMPLING,DENSE,K,ACTIVATION,BATCHNORM,DROPOUT) returns the
    %   layers of patworks.decomposition.ConvAutoencoder for spectra of P
    %   variables (network input shape [P 1]). With B = numel(FILTERS)
    %   blocks (scalar KERNELS and POOLS apply to every block) and
    %   LENGTHS(1) = P, LENGTHS(i+1) = floor(LENGTHS(i)/POOLS(i)) the axis
    %   length after block i:
    %
    %   Encoder (the first NENC layers; output K latent codes):
    %       convolution blocks (convBlocks: conv1d -> batch normalisation
    %       -> ACTIVATION -> POOLING pooling by POOLS(i)), flatten, dense
    %       blocks DENSE (denseBlocks), a linear dense layer of K units
    %   Decoder (output P values per row):
    %       dense blocks DENSE reversed, a dense layer of
    %       LENGTHS(B+1)*FILTERS(B) units, unflatten to LENGTHS(B+1)
    %       positions of FILTERS(B) channels, batch normalisation,
    %       ACTIVATION; then for i = B..1: upsample1d (UPSAMPLING,
    %       "linear" or "nearest") to exactly LENGTHS(i) positions (left
    %       out when POOLS(i) is 1) and a stride-1 "same" convolution of
    %       size KERNELS(i) with FILTERS(i-1) filters, batch normalisation
    %       and ACTIVATION for i > 1, or one linear filter for i = 1;
    %       flatten
    %
    %   Each decoder stage resizes to the length its encoder block had
    %   before pooling, so the output has P values for every P; a length
    %   that is not a multiple of the pool size loses its last positions in
    %   the encoder (pooling without padding) and gets them back from the
    %   resize. P must be at least prod(POOLS): below it a pooling layer has
    %   too few positions and buildNetwork reports the problem.
    blocks = numel(filters);
    kernelSizes = kernelSizes .* ones(1, blocks);
    poolSizes = poolSizes .* ones(1, blocks);
    axisLengths = numVariables * ones(1, blocks + 1);
    for i = 1:blocks
        axisLengths(i + 1) = floor(axisLengths(i) / poolSizes(i));
    end
    scheme = patworks.internal.nn.weightInit(activation);
    encoder = [patworks.internal.nn.convBlocks(filters, kernelSizes, poolSizes, pooling, activation, batchNorm), ...
        {struct('Type', "flatten")}, ...
        patworks.internal.nn.denseBlocks(denseSizes, activation, batchNorm, dropout), ...
        {struct('Type', "dense", 'Units', latentDimension, 'Init', "glorot")}];
    numEncoderLayers = numel(encoder);

    decoder = [patworks.internal.nn.denseBlocks(fliplr(denseSizes), activation, batchNorm, dropout), ...
        {struct('Type', "dense", 'Units', axisLengths(end) * filters(end), 'Init', scheme), ...
        struct('Type', "unflatten", 'Shape', [axisLengths(end), filters(end)])}];
    if batchNorm
        decoder{end + 1} = struct('Type', "batchnorm");
    end
    decoder{end + 1} = struct('Type', "activation", 'Function', activation);
    for i = blocks:-1:1
        if poolSizes(i) > 1
            decoder{end + 1} = struct('Type', "upsample1d", 'OutputLength', axisLengths(i), ...
                'Method', upsampling); %#ok<AGROW>
        end
        if i > 1
            decoder{end + 1} = struct('Type', "conv1d", 'NumFilters', filters(i - 1), ...
                'KernelSize', kernelSizes(i), 'Stride', 1, 'Dilation', 1, 'Padding', "same", 'Init', scheme); %#ok<AGROW>
            if batchNorm
                decoder{end + 1} = struct('Type', "batchnorm"); %#ok<AGROW>
            end
            decoder{end + 1} = struct('Type', "activation", 'Function', activation); %#ok<AGROW>
        else
            decoder{end + 1} = struct('Type', "conv1d", 'NumFilters', 1, ...
                'KernelSize', kernelSizes(i), 'Stride', 1, 'Dilation', 1, 'Padding', "same", 'Init', "glorot"); %#ok<AGROW>
        end
    end
    decoder{end + 1} = struct('Type', "flatten");
    specs = [encoder, decoder];
end
