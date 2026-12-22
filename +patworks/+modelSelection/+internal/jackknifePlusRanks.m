function [lowerRank, upperRank] = jackknifePlusRanks(n, confidence)
    %jackknifePlusRanks - Order-statistic ranks of the jackknife+-after-bootstrap limits
    %   [KLO, KHI] = jackknifePlusRanks(N, C) returns the ranks of the lower
    %   and upper limits among N candidates (Kim, Xu & Barber 2020): with
    %   alpha = 1 - C, the floor(alpha*(N+1))-th smallest of mu_{-i}(x) - R_i
    %   and the ceil((1-alpha)*(N+1))-th smallest of mu_{-i}(x) + R_i. When
    %   alpha*(N+1) < 1 these ranks do not exist and both are 0: the limits
    %   are -Inf and +Inf.
    %
    %   The upper rank comes from C and the lower one is N + 1 - KHI. Forming
    %   1 - C first is not exact in binary (1 - 0.9 = 0.09999999999999998)
    %   and can lose a rank.
    %
    %   References:
    %       Kim, B., Xu, C., Barber, R.F. (2020). Predictive inference is
    %       free with the jackknife+-after-bootstrap. Advances in Neural
    %       Information Processing Systems 33.
    %
    %   See also patworks.modelSelection.bootstrapPLS
    upperRank = patworks.internal.coverageRank(n, confidence);
    lowerRank = n + 1 - upperRank;
    if lowerRank < 1
        lowerRank = 0;
        upperRank = 0;
    end
end
