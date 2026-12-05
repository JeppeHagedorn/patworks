function inverse = numpyPinv(X)
    %numpyPinv - Apply NumPy pinv's default relative singular cutoff of 1e-15
    [left, singular, right] = patworks.adaptation.internal.thinSvd(X);
    keep = singular > 1e-15*max(singular);
    if ~any(keep)
        inverse = zeros(size(X, 2), size(X, 1));
        return
    end
    inverse = (right(:, keep) ./ singular(keep).') * left(:, keep).';
end
