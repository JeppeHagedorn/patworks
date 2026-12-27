function [step, digits] = niceStep(span)
    %niceStep - Round step for settings that somebody has to dial in
    %   STEP = niceStep(SPAN) returns for every factor range in SPAN the
    %   largest of the numbers 1, 2 and 5 times a power of ten that is not
    %   above one hundredth of the range. A range of 40 gives 0.2, a range of
    %   3 gives 0.02. Rounding a setting to STEP moves it by at most half a
    %   percent of the range.
    %
    %   [STEP,DIGITS] = niceStep(SPAN) also returns the number of decimals of
    %   STEP, so that round(value,DIGITS(k)) removes the rounding error of a
    %   multiple of STEP(k) without changing it. DIGITS is negative when STEP
    %   is 10 or more.
    %
    %   SPAN is an array of positive finite ranges. Both outputs have its size.
    %
    %   See also directSearch, patworks.doe.FactorSchema
    arguments
        span double {mustBeReal, mustBeFinite, mustBePositive}
    end
    share = span/100;
    % The two margins keep exact cases exact: 0.001 may be stored just below
    % 10^-3, and 0.05/0.01 just below 5.
    exponent = floor(log10(share) + 1e-12);
    lead = share./10.^exponent;
    step = ones(size(span));
    step(lead >= 2 - 1e-9) = 2;
    step(lead >= 5 - 1e-9) = 5;
    digits = 0 - exponent;                       % 0 and not -0 for steps from 1 to 9
    % Dividing by a whole power of ten gives the double nearest to 0.02 or
    % 0.005; multiplying by 10^-2 or 10^-3 need not.
    small = digits > 0;
    step(small) = step(small)./10.^digits(small);
    step(~small) = step(~small).*10.^exponent(~small);
end
