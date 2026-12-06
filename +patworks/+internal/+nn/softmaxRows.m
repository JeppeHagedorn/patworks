function P = softmaxRows(Z)
    %softmaxRows - Class probabilities from logits, one row per sample
    %   P = softmaxRows(Z) returns exp(Z) normalised over each row, shifted
    %   by the row maximum to avoid overflow.
    P = exp(Z - max(Z, [], 2));
    P = P ./ sum(P, 2);
end
