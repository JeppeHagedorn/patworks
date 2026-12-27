function p = noncentralFUpperTail(f, df1, df2, lambda)
    %noncentralFUpperTail - Upper tail probability of the noncentral F distribution
    %   P = noncentralFUpperTail(F, DF1, DF2, LAMBDA) returns P(X > F) for X
    %   with a noncentral F distribution on DF1 and DF2 degrees of freedom and
    %   noncentrality LAMBDA, the sum of the squared standardized means. All
    %   inputs are scalars. This is the power of an F test with critical value
    %   F; for DF1 = 1 it is that of the two-sided t test. P is NaN when an
    %   input is NaN.
    %
    %   Algorithm: X is a Poisson mixture of central variables, so P is a sum
    %   of incomplete beta functions with Poisson weights of mean LAMBDA/2.
    %   The terms within 8 standard deviations (and 30 terms) of the mean are
    %   added; the rest is below 1e-14. LAMBDA counts as 1e6 above that value,
    %   which keeps the sum short and gives a lower bound of P.
    %
    %   References:
    %       Johnson, N.L., Kotz, S. and Balakrishnan, N. (1995). Continuous
    %         Univariate Distributions, vol. 2, 2nd ed. Wiley (chapter 30).
    %
    %   See also fUpperTail, patworks.doe.designPower
    if any(isnan([f df1 df2 lambda]))
        p = NaN;
        return
    end
    x = 1/(1 + df2/(df1*f));           % df1*f/(df1*f + df2), also for infinite F
    half = min(lambda, 1e6)/2;
    if half == 0
        p = betainc(x, df1/2, df2/2, 'upper');
        return
    end
    width = 8*sqrt(half) + 30;
    count = max(0, floor(half - width)):ceil(half + width);
    weight = exp(count*log(half) - half - gammaln(count + 1));
    weight = weight/sum(weight);       % rounding of count*log(half) at a large mean
    p = min(1, sum(weight.*betainc(x, df1/2 + count, df2/2, 'upper')));
end
