function scheme = weightInit(activation)
    %weightInit - Initialisation scheme for a layer followed by ACTIVATION
    %   SCHEME = weightInit(ACTIVATION) is "he" for relu, leakyrelu and elu
    %   (He et al. 2015) and "glorot" otherwise (Glorot & Bengio 2010).
    if any(activation == ["relu", "leakyrelu", "elu"])
        scheme = "he";
    else
        scheme = "glorot";
    end
end
