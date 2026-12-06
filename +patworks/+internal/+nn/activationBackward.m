function dX = activationBackward(name, dY, X, Y, alpha)
    %activationBackward - Gradient of activationForward
    %   DX = activationBackward(NAME,DY,X,Y,ALPHA) multiplies DY by the
    %   derivative of the activation at the input X (output Y). At the kink
    %   of relu, leakyrelu and elu (x = 0) the left derivative is used.
    switch name
        case "relu"
            dX = dY .* (X > 0);
        case "leakyrelu"
            dX = dY .* ((X > 0) + alpha * (X <= 0));
        case "elu"
            dX = dY .* ((X > 0) + (X <= 0) .* (Y + alpha));
        case "tanh"
            dX = dY .* (1 - Y.^2);
        case "sigmoid"
            dX = dY .* Y .* (1 - Y);
        otherwise   % "linear"
            dX = dY;
    end
end
