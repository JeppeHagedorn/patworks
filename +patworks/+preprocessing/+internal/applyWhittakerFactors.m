function Y = applyWhittakerFactors(factors, X)
    %applyWhittakerFactors - Solve rowwise Whittaker systems from cached factors
    rhs = X.' .* factors.Weights;
    if factors.IsBanded
        Y = (factors.Upper \ (factors.Lower \ rhs)).';
    else
        solution = factors.Upper \ (factors.Lower \ rhs(factors.RowPerm, :));
        Y = zeros(size(X));
        Y(:, factors.ColPerm) = solution.';
    end
end
