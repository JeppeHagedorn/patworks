function Y = activationForward(name, X, alpha)
    %activationForward - Elementwise activation functions of the network core
    %   Y = activationForward(NAME,X,ALPHA) applies "relu" max(x,0),
    %   "leakyrelu" max(x,0)+ALPHA*min(x,0), "elu" max(x,0)+ALPHA*(exp(min(x,0))-1)
    %   (Clevert et al. 2016), "tanh", "sigmoid" 1/(1+exp(-x)) or "linear".
    %   The expressions use only max, min, exp and arithmetic, so the same
    %   code runs on numeric arrays and on dlarray (Deep Learning Toolbox
    %   backend) and both backends compute the same function.
    switch name
        case "relu"
            Y = max(X, 0);
        case "leakyrelu"
            Y = max(X, 0) + alpha * min(X, 0);
        case "elu"
            Y = max(X, 0) + alpha * (exp(min(X, 0)) - 1);
        case "tanh"
            Y = tanh(X);
        case "sigmoid"
            Y = 1 ./ (1 + exp(-X));
        otherwise   % "linear"
            Y = X;
    end
end
