function [loss, dY] = lossValue(kind, Yhat, T, weights, delta)
    %lossValue - Training loss of a mini-batch and its gradient
    %   [LOSS,DY] = lossValue(KIND,YHAT,T,W,DELTA) returns the weighted mean
    %   loss of the N rows of the network output YHAT against the targets T
    %   and, with two outputs, DY = dLOSS/dYHAT. W is an N-by-1 vector of
    %   sample weights ([] for equal weights); the loss is
    %   sum_i W(i)*l_i / sum_i W(i).
    %       "mse"          l_i = mean_j (YHAT(i,j)-T(i,j))^2
    %       "huber"        l_i = mean_j h(YHAT(i,j)-T(i,j)), h(r) = r^2/2
    %                      for |r| <= DELTA, DELTA*(|r|-DELTA/2) beyond
    %                      (Huber 1964), written as c^2/2 + DELTA*(|r|-c)
    %                      with c = min(|r|,DELTA)
    %       "crossentropy" l_i = -sum_j T(i,j)*log(softmax(YHAT(i,:))_j),
    %                      YHAT are logits and T one-hot rows; the
    %                      log-softmax is shifted by the row maximum
    %   The loss expressions run on dlarray too (Deep Learning Toolbox
    %   backend), so both backends minimise the same function.
    N = size(Yhat, 1);
    if isempty(weights)
        weights = ones(N, 1);
    end
    total = sum(weights);
    switch kind
        case "mse"
            R = Yhat - T;
            q = size(R, 2);
            loss = sum(weights .* sum(R.^2, 2)) / (q * total);
            if nargout > 1
                dY = (2 / (q * total)) * (weights .* R);
            end
        case "huber"
            R = Yhat - T;
            q = size(R, 2);
            magnitude = abs(R);
            clipped = min(magnitude, delta);
            loss = sum(weights .* sum(0.5 * clipped.^2 + delta * (magnitude - clipped), 2)) / (q * total);
            if nargout > 1
                dY = (weights .* (clipped .* sign(R))) / (q * total);
            end
        otherwise   % "crossentropy"
            shifted = Yhat - max(Yhat, [], 2);
            logP = shifted - log(sum(exp(shifted), 2));
            loss = -sum(weights .* sum(T .* logP, 2)) / total;
            if nargout > 1
                dY = (weights .* (exp(logP) - T)) / total;
            end
    end
end
