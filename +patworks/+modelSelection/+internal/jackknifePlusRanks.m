function [lowerRank, upperRank] = jackknifePlusRanks(n, confidence)
    %jackknifePlusRanks - Order-statistic ranks of the jackknife+-after-bootstrap limits
    %   [KLO, KHI] = jackknifePlusRanks(N, C) returns the ranks of the lower
    %   and upper limits among N candidates (Kim, Xu & Barber 2020): with
    %   alpha = 1 - C, the floor(alpha*(N+1))-th smallest of mu_{-i}(x) - R_i
    %   and the ceil((1-alpha)*(N+1))-th smallest of mu_{-i}(x) + R_i. When
    %   alpha*(N+1) < 1 these ranks do not exist and both are 0: the limits
    %   are -Inf and +Inf.
    %
    %   1 - C is not exact in binary (1 - 0.9 = 0.09999999999999998), so
    %   alpha*(N+1) can fall just below an integer it equals in decimal
    %   (1.9999999999999996 for C = 0.9, N = 19) and a plain floor would
    %   give one rank too few. The floor therefore carries a relative guard
    %   of 4*eps, far below the spacing 1/(N+1) of real non-integer values
    %   for any practical N, and the upper rank is N + 1 - KLO, which equals
    %   ceil((1-alpha)*(N+1)) exactly in real arithmetic.
    %
    %   References:
    %       Kim, B., Xu, C., Barber, R.F. (2020). Predictive inference is
    %       free with the jackknife+-after-bootstrap. Advances in Neural
    %       Information Processing Systems 33.
    %
    %   See also patworks.modelSelection.bootstrapPLS
    alpha = 1 - confidence;
    lowerRank = floor(alpha * (n + 1) * (1 + 4 * eps));
    if lowerRank < 1
        lowerRank = 0;
        upperRank = 0;
        return
    end
    upperRank = n + 1 - lowerRank;
end
