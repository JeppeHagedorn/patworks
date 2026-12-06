function p = plattProbability(decision, A, B)
    %plattProbability - Evaluate Platt's sigmoid 1/(1+exp(A*f+B)) stably
    %   P = plattProbability(F, A, B) works column-wise when A and B are
    %   row vectors (one sigmoid per column of F).
    %
    %   See also plattSigmoidFit
    fApB = decision .* A + B;
    p = zeros(size(fApB));
    positive = fApB >= 0;
    e = exp(-fApB(positive));
    p(positive) = e ./ (1 + e);
    p(~positive) = 1 ./ (1 + exp(fApB(~positive)));
end
