function specs = denseBlocks(sizes, activation, batchNorm, dropout)
    %denseBlocks - Layer specifications of hidden dense blocks
    %   SPECS = denseBlocks(SIZES,ACTIVATION,BATCHNORM,DROPOUT) returns, for
    %   every entry h of SIZES, the layers dense(h) -> batch normalisation
    %   (when BATCHNORM) -> ACTIVATION -> dropout (when DROPOUT > 0), as
    %   specifications for buildNetwork. Weights use He initialisation before
    %   relu-type activations and Glorot initialisation otherwise.
    specs = cell(1, 0);
    scheme = patworks.internal.nn.weightInit(activation);
    for h = reshape(sizes, 1, [])
        specs{end + 1} = struct('Type', "dense", 'Units', h, 'Init', scheme); %#ok<AGROW>
        if batchNorm
            specs{end + 1} = struct('Type', "batchnorm"); %#ok<AGROW>
        end
        specs{end + 1} = struct('Type', "activation", 'Function', activation); %#ok<AGROW>
        if dropout > 0
            specs{end + 1} = struct('Type', "dropout", 'Rate', dropout); %#ok<AGROW>
        end
    end
end

