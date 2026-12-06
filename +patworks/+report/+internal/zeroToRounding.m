function value = zeroToRounding(value, responseScale)
    %zeroToRounding - Set errors that are zero up to rounding error to exactly 0
    %   V = zeroToRounding(V,S) returns V with every element whose magnitude
    %   is below 1e-12 times the response scale S (the largest absolute
    %   reference value of the set) set to 0. The calibration bias of a
    %   model with an intercept is zero by construction and comes out of
    %   the arithmetic as, say, 3.3e-16: a report prints it as 0.
    %
    %   NaN and Inf are kept. V is returned unchanged when S is empty, not
    %   finite or not positive.
    if isempty(value) || isempty(responseScale)
        return
    end
    responseScale = double(responseScale(1));
    if ~isfinite(responseScale) || responseScale <= 0
        return
    end
    value(abs(value) < 1e-12 * responseScale) = 0;
end
