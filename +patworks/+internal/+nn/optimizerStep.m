function [net, state] = optimizerStep(net, grads, state, list, settings, learningRate)
    %optimizerStep - One parameter update by Adam, AdamW or SGD with momentum
    %   [NET,STATE] = optimizerStep(NET,GRADS,STATE,LIST,SETTINGS,LR)
    %   updates every parameter in LIST (parameterList) with its gradient in
    %   GRADS{layer}.(name). STATE = [] starts a new optimiser (moments zero,
    %   step 0). SETTINGS has Optimizer ("adam", "adamw" or "sgdm") and
    %   WeightDecay (lambda, applied to weights W only). With g the
    %   gradient and t the step number:
    %
    %   adam  (Kingma & Ba 2015, Algorithm 1; L2 penalty added to g):
    %       g = g + lambda*w;  m = b1*m + (1-b1)*g;  v = b2*v + (1-b2)*g.^2
    %       w = w - LR * (m/(1-b1^t)) ./ (sqrt(v/(1-b2^t)) + eps)
    %   adamw (Loshchilov & Hutter 2019, decoupled weight decay):
    %       m, v from g as above;
    %       w = w - LR * ((m/(1-b1^t)) ./ (sqrt(v/(1-b2^t)) + eps) + lambda*w)
    %   sgdm  (heavy-ball momentum, as PyTorch SGD):
    %       g = g + lambda*w;  m = mu*m + g;  w = w - LR*m
    %
    %   b1 = 0.9, b2 = 0.999, eps = 1e-8, mu = 0.9.
    beta1 = 0.9;
    beta2 = 0.999;
    epsilon = 1e-8;
    momentum = 0.9;
    numParams = numel(list);
    if isempty(state)
        state = struct('Step', 0, 'M', {cell(1, numParams)}, 'V', {cell(1, numParams)});
        for i = 1:numParams
            value = net.Layers{list(i).Layer}.Params.(list(i).Name);
            state.M{i} = zeros(size(value));
            state.V{i} = zeros(size(value));
        end
    end
    state.Step = state.Step + 1;
    t = state.Step;
    correction1 = 1 - beta1^t;
    correction2 = 1 - beta2^t;
    method = settings.Optimizer;
    for i = 1:numParams
        k = list(i).Layer;
        name = list(i).Name;
        w = net.Layers{k}.Params.(name);
        g = grads{k}.(name);
        decay = settings.WeightDecay * list(i).Decay;
        switch method
            case "adamw"
                m = beta1 * state.M{i} + (1 - beta1) * g;
                v = beta2 * state.V{i} + (1 - beta2) * g.^2;
                w = w - learningRate * ((m / correction1) ./ (sqrt(v / correction2) + epsilon) + decay * w);
                state.V{i} = v;
            case "sgdm"
                m = momentum * state.M{i} + (g + decay * w);
                w = w - learningRate * m;
            otherwise   % "adam"
                g = g + decay * w;
                m = beta1 * state.M{i} + (1 - beta1) * g;
                v = beta2 * state.V{i} + (1 - beta2) * g.^2;
                w = w - learningRate * (m / correction1) ./ (sqrt(v / correction2) + epsilon);
                state.V{i} = v;
        end
        state.M{i} = m;
        net.Layers{k}.Params.(name) = w;
    end
end
