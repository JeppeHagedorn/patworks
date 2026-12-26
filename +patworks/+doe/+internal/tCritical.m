function critical = tCritical(alpha, df)
    %tCritical - Two-sided critical value of the t distribution
    %   C = tCritical(ALPHA, DF) returns the value C with P(|T| > C) = ALPHA
    %   for a scalar ALPHA between 0 and 1 and an array DF of degrees of
    %   freedom, which need not be whole numbers. C is NaN where DF is not
    %   positive and finite. The formula is the one in
    %   ResponseSurfaceModel.predict, so intervals from both agree exactly.
    %
    %   References:
    %       Johnson, N.L., Kotz, S. and Balakrishnan, N. (1995). Continuous
    %         Univariate Distributions, vol. 2, 2nd ed. Wiley.
    %
    %   See also fUpperTail, patworks.doe.ResponseSurfaceModel
    critical = NaN(size(df));
    ok = df > 0 & isfinite(df);
    if any(ok, "all")
        tail = betaincinv(alpha, df(ok)/2, 0.5);
        critical(ok) = sqrt(df(ok).*(1./tail - 1));
    end
end
