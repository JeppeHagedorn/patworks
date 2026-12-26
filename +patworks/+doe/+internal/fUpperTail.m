function p = fUpperTail(F, df1, df2)
    %fUpperTail - Upper tail probability of the F distribution
    %   P = fUpperTail(F, DF1, DF2) returns P(X > F) for X with an F
    %   distribution on DF1 and DF2 degrees of freedom, from the incomplete
    %   beta function of base MATLAB. The inputs are scalars or arrays of
    %   compatible sizes; degrees of freedom need not be whole numbers. The
    %   two-sided p-value of a t statistic T is fUpperTail(T.^2, 1, DF).
    %
    %   P is NaN where F is NaN or a number of degrees of freedom is not
    %   positive and finite. F = Inf gives 0. A value below zero, which only
    %   rounding can produce, counts as zero and gives 1.
    %
    %   References:
    %       Johnson, N.L., Kotz, S. and Balakrishnan, N. (1995). Continuous
    %         Univariate Distributions, vol. 2, 2nd ed. Wiley.
    %
    %   See also tCritical, termSumsOfSquares
    shape = zeros(size(F + df1 + df2));
    F = max(double(F) + shape, 0, "includenan");
    df1 = double(df1) + shape;
    df2 = double(df2) + shape;
    p = NaN(size(shape));
    ok = ~isnan(F) & df1 > 0 & df2 > 0 & isfinite(df1) & isfinite(df2);
    if any(ok, "all")
        p(ok) = betainc(df2(ok)./(df2(ok) + df1(ok).*F(ok)), df2(ok)/2, df1(ok)/2);
    end
end
