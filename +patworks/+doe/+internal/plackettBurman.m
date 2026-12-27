function values = plackettBurman(numRuns)
    %plackettBurman - Coded runs of a Plackett-Burman two-level design
    %   VALUES = plackettBurman(N) returns the N-by-(N-1) matrix of -1 and +1
    %   whose columns are orthogonal to each other and to the constant. N is
    %   8, 12, 16, 20, 24, 28, 32, 36, 40, 44 or 48. A design for fewer
    %   factors uses the first columns. The caller checks N and appends the
    %   runs with all signs changed when it needs a fold-over.
    %
    %   Except for 28 and 40 runs, row i is the first row shifted i-1 places
    %   to the right and the last row is all -1. For N-1 a prime the first row
    %   has +1 at position 1 and at 1+x for every nonzero square x modulo N-1.
    %   For 28 runs the quadratic characters of the field with 27 elements
    %   take the place of the shifted rows. For 40 runs the 20-run design H is
    %   doubled as [H, H, 1; H, -H, -1]. The +-1 column comes last because
    %   main effects are fully aliased with two-factor interactions only
    %   through it, that is with 39 factors.
    %
    %   The designs for 8 and 16 runs are regular fractions: main effects are
    %   fully aliased with interactions. In the others the aliasing is
    %   partial (40 runs: up to 38 factors).
    %
    %   References:
    %       Plackett, R.L. and Burman, J.P. (1946). The design of optimum
    %         multifactorial experiments. Biometrika 33, 305-325.
    %       Paley, R.E.A.C. (1933). On orthogonal matrices. Journal of
    %         Mathematics and Physics 12, 311-320.
    %
    %   See also quadraticCharacter, fractionalFactorial, patworks.doe.design
    numColumns = numRuns - 1;
    switch numRuns
        case 28
            values = [patworks.doe.internal.quadraticCharacter(numColumns) + eye(numColumns); ...
                -ones(1, numColumns)];
            return
        case 40
            half = patworks.doe.internal.plackettBurman(20);
            column = ones(20, 1);
            values = [half, half, column; half, -half, -column];
            return
        case 16
            first = 2*('++++-+-++--+---' == '+') - 1;
        case 36
            first = 2*('-+-+++---+++++-+++--+----+-+-++--+-' == '+') - 1;
        otherwise
            first = -ones(1, numColumns);
            first([1, 1 + mod((1:numColumns-1).^2, numColumns)]) = 1;
    end
    values = -ones(numRuns, numColumns);
    for i = 1:numColumns
        values(i, :) = circshift(first, i - 1, 2);
    end
end
