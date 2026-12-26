function values = fractionalFactorial(generators)
    %fractionalFactorial - Coded runs of a two-level fractional factorial
    %   VALUES = fractionalFactorial(G) returns the 2^K-by-p matrix of -1 and
    %   +1 for the generators G of parseGenerators. Rows follow the full
    %   factorial of the K base factors in standard order, letter a changing
    %   slowest. Column j is the product of the base columns of the letters
    %   of word j, times its sign: the letters choose the base columns, not
    %   the position of the word. The caller checks G.NumRuns first.
    %
    %   References:
    %       Finney, D.J. (1945). The fractional replication of factorial
    %       arrangements. Annals of Eugenics 12, 291-301.
    %       Box, G.E.P., Hunter, J.S. (1961). The 2^(k-p) fractional
    %       factorial designs. Technometrics 3, 311-351 and 449-458.
    %
    %   See also patworks.doe.internal.parseGenerators,
    %   patworks.doe.internal.twoLevelFactorial
    base = patworks.doe.internal.twoLevelFactorial(generators.NumBaseFactors);
    numFactors = numel(generators.Signs);
    values = zeros(size(base, 1), numFactors);
    for j = 1:numFactors
        values(:, j) = generators.Signs(j)*prod(base(:, generators.Incidence(j, :)), 2);
    end
end
