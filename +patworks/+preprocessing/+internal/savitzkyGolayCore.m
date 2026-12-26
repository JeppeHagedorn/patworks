function Y = savitzkyGolayCore(X, windowLength, polyorder, deriv, mode, shortInterp)
    %savitzkyGolayCore - Apply rowwise polynomial filtering
    %   Y = savitzkyGolayCore(X, W, P, D, MODE, SHORTINTERP) filters every
    %   row of X (n-by-p) with the Savitzky-Golay filter of window W and
    %   polynomial degree P, returning the fitted value (D = 0) or the D-th
    %   derivative per variable step (Savitzky & Golay 1964). MODE is the
    %   end handling ("nearest", "mirror", "constant", "wrap", "interp").
    %   SHORTINTERP (SavGol passes Derivative == 0) does two things: with
    %   MODE = "interp" a row shorter than W falls back to "nearest"
    %   padding instead of an error, and the coefficients are divided by
    %   their sum. For D = 0 that sum is 1 analytically (the filter
    %   reproduces constants), so the division only removes round-off; it
    %   must not be used for derivatives, whose coefficients sum to 0.
    %
    %   Derivatives that are zero in exact arithmetic (a constant spectrum,
    %   an odd derivative at a mirrored end) are returned as exactly zero;
    %   see derivativeZeros.
    %
    %   Coefficients: with m = (W-1)/2, offsets u_j = (j - m)/m scaled to
    %   [-1, 1] (j = 0..W-1) and the W-by-(P+1) design A(j,k+1) = u_j^k, the
    %   least-squares polynomial through a window y has coefficients
    %   beta = pinv(A)*y, and its D-th derivative per variable step at the
    %   centre is D!*beta_D/m^D = h'*y with h = pinv(A')*e_D*D!/m^D. Powers
    %   of unscaled offsets span so many decades that long windows with high
    %   orders lose the high-order terms to rounding; the scaled design keeps
    %   them, and orders it cannot represent either are an error (see
    %   savitzkyGolayDesign). The coefficients are computed, not taken from
    %   the 1964 tables, so the table errors corrected by Steinier, Termonia
    %   & Deltour (1972) do not arise.
    %
    %   References:
    %       Savitzky, A., Golay, M.J.E. (1964). Smoothing and
    %       differentiation of data by simplified least squares procedures.
    %       Analytical Chemistry 36, 1627-1639.
    %       Steinier, J., Termonia, Y., Deltour, J. (1972). Comments on
    %       smoothing and differentiation of data by simplified least
    %       square procedure. Analytical Chemistry 44, 1906-1909.
    %
    %   See also savitzkyGolayDesign, padRows, derivativeZeros
    nFeatures = size(X, 2);
    halfWindow = floor(windowLength / 2);
    if mode == "interp" && nFeatures < windowLength
        if ~shortInterp
            error('patworks:preprocessing:WindowTooLong', ...
                'Window cannot exceed the feature count in interp mode.');
        end
        mode = "nearest";
    end
    if deriv > polyorder
        Y = zeros(size(X));
        return
    end

    [design, half] = patworks.preprocessing.internal.savitzkyGolayDesign( ...
        windowLength, polyorder);
    target = zeros(polyorder + 1, 1);
    target(deriv + 1) = factorial(deriv);
    coefficients = (pinv(design.') * target) / half^deriv;
    if shortInterp
        coefficients = coefficients / sum(coefficients);
    end

    % Even windows evaluate midway between the current and next feature.
    leftWidth = floor((windowLength - 1) / 2);
    rightWidth = windowLength - leftWidth - 1;
    padMode = mode;
    if padMode == "interp"
        padMode = "nearest";
    end
    padded = patworks.preprocessing.internal.padRows(X, leftWidth, rightWidth, padMode);
    % conv2 flips its kernel; flipping h first gives the correlation
    % Y(i) = sum_j h_j*x(i - leftWidth + j - 1) that the filter defines.
    Y = conv2(padded, flipud(coefficients).', 'valid');

    % "interp" ends: fit the degree-P polynomial to the first (last) W
    % values by least squares and replace the first (last) floor(W/2)
    % outputs by its D-th derivative at those samples' own positions (on
    % the scaled offsets of the design), as SciPy's
    % savgol_filter(mode="interp") does. With an even window the interior
    % outputs sit half a step to the right (above) but the edge outputs do
    % not.
    if mode == "interp"
        leftCoefficients = design \ X(:, 1:windowLength).';
        rightCoefficients = design \ X(:, end-windowLength+1:end).';
        powers = deriv:polyorder;
        derivativeScale = arrayfun(@(k) factorial(k) / factorial(k - deriv), powers);
        leftOffsets = ((0:halfWindow-1).' - half) / half;
        rightOffsets = ((windowLength-halfWindow:windowLength-1).' - half) / half;
        leftEval = leftOffsets.^(powers - deriv) .* derivativeScale / half^deriv;
        rightEval = rightOffsets.^(powers - deriv) .* derivativeScale / half^deriv;
        Y(:, 1:halfWindow) = (leftEval * leftCoefficients(deriv+1:end, :)).';
        Y(:, end-halfWindow+1:end) = (rightEval * rightCoefficients(deriv+1:end, :)).';
    end

    [ends, constants] = patworks.preprocessing.internal.derivativeZeros( ...
        coefficients, mode, nFeatures);
    Y(:, ends) = 0;
    if constants
        Y(patworks.preprocessing.internal.flatRows(X), :) = 0;
    end
end
