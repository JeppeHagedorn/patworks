function [Y, details] = applyVariableSorting(X, weights, design, projection, zeroScale)
    %applyVariableSorting - Apply calibrated VSN weights to spectra
    %   [Y, D] = applyVariableSorting(X, W, B, G, POLICY) removes from each
    %   row of X its weighted least-squares fit on the baseline basis B
    %   (P-by-M; G is the cached P-by-M weighted projection, so the fitted
    %   coefficients are X*G) and divides the residual by the sample
    %   standard deviation of its weighted values, std(z.*W). With M = 0
    %   only the division is applied. Each row is first divided by its
    %   largest absolute value (Factor1) to avoid overflow; the reported
    %   divisor is Factor1.*Factor2, where Factor2 is the spread of the
    %   scaled residual. Rows with zero or unresolved spread follow POLICY
    %   ("error" marks them rejected, "zero" returns zeros).
    %
    %   See also fitVariableSorting, normalizationDetails, flatNormalization
    %   Rabatel, Marini, Walczak & Roger (2020), VSN: Variable sorting for
    %   normalization, J. Chemom. 34(2):e3164.
    p = size(X, 2);
    amplitude = max(abs(X), [], 2);
    amplitude(amplitude == 0) = 1;
    scaled = X ./ amplitude;
    if size(design, 2) > 0
        scaled = scaled - (scaled * projection) * design.';
    end
    spread = std(scaled .* weights, 0, 2);
    % Rows are scaled to unit amplitude, so an absolute round-off bound
    % separates genuinely flat residuals from real spread.
    threshold = 8 * p * eps * max(abs(weights));
    flat = ~(spread > threshold);
    Y = scaled ./ spread;
    divisor = amplitude .* spread;
    details = patworks.preprocessing.internal.normalizationDetails( ...
        divisor, divisor, find(weights ~= 0));
    details.Weights = weights;
    details.Factor1 = amplitude;
    details.Factor2 = spread;
    if any(flat)
        [Y, details] = patworks.preprocessing.internal.flatNormalization( ...
            Y, details, flat, zeroScale);
    end
end
