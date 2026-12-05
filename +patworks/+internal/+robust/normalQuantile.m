function z = normalQuantile(probability)
    %normalQuantile - Standard normal quantile from the complementary error function
    %   Z = normalQuantile(P) returns the P quantile of N(0,1),
    %   Z = -sqrt(2)*erfcinv(2*P). Base MATLAB only.
    %
    %   See also erfcinv
    z = -sqrt(2) * erfcinv(2 * probability);
end
