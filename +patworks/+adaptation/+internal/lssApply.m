function Y = lssApply(X, temperature, coefficients, center, halfWidth, reference)
    %lssApply - Standardise spectra to the reference temperature by LSS
    %   Y = lssApply(X,T,C,CENTER,HALFWIDTH,TREF) converts each row of X,
    %   measured at the temperature in the column vector T, to the reference
    %   temperature TREF with the loading polynomials C of lssFit (Chen,
    %   Morris and Martin 2005; Chen and Martin 2007, eq 8). For a row x at
    %   temperature t the scores are s = x*pinv(P(t)') and the result is
    %   x + s*(P(TREF) - P(t))'. Rows that share a temperature are solved
    %   together; pinv keeps the solve defined when P(t) loses rank.
    %
    %   See also patworks.adaptation.internal.lssFit,
    %   patworks.adaptation.internal.lssLoadings
    referenceLoadings = patworks.adaptation.internal.lssLoadings( ...
        coefficients, (reference - center)/halfWidth);
    [distinct, ~, group] = unique(temperature);
    [sortedGroup, order] = sort(group);
    stops = [0; find(diff(sortedGroup)); numel(order)];
    Y = X;
    for k = 1:numel(distinct)
        members = order(stops(k) + 1:stops(k + 1));
        current = patworks.adaptation.internal.lssLoadings( ...
            coefficients, (distinct(k) - center)/halfWidth);
        scores = X(members, :)*pinv(current).';
        Y(members, :) = X(members, :) + scores*(referenceLoadings - current).';
    end
end
