function basis = variableSortingBasis(numVariables, numTerms)
    %variableSortingBasis - Polynomial baseline basis over variable position
    %   B = variableSortingBasis(P, M) returns the P-by-M monomial basis
    %   [1, t, t.^2, ...] on t = linspace(-1,1,P).' used for the VSN
    %   baseline. M = 0 returns a P-by-0 matrix (multiplicative model).
    %
    %   See also fitVariableSorting, applyVariableSorting
    %   Rabatel, Marini, Walczak & Roger (2020), VSN: Variable sorting for
    %   normalization, J. Chemom. 34(2):e3164.
    position = linspace(-1, 1, numVariables).';
    basis = position .^ (0:numTerms-1);
end
