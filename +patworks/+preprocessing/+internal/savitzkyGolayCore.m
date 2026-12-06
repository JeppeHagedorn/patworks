function Y = savitzkyGolayCore(X, windowLength, polyorder, deriv, mode, shortInterp)
    %savitzkyGolayCore - Apply rowwise polynomial filtering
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

    offsets = (0:windowLength-1) - (windowLength - 1) / 2;
    design = offsets(:).^(0:polyorder);
    target = zeros(polyorder + 1, 1);
    target(deriv + 1) = factorial(deriv);
    coefficients = pinv(design.') * target;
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
    Y = conv2(padded, flipud(coefficients).', 'valid');

    if mode == "interp"
        localPositions = (0:windowLength-1).';
        edgeDesign = localPositions.^(0:polyorder);
        leftCoefficients = edgeDesign \ X(:, 1:windowLength).';
        rightCoefficients = edgeDesign \ X(:, end-windowLength+1:end).';
        powers = deriv:polyorder;
        derivativeScale = arrayfun(@(k) factorial(k) / factorial(k - deriv), powers);
        leftEval = ((0:halfWindow-1).').^(powers - deriv) .* derivativeScale;
        rightEval = ((windowLength-halfWindow:windowLength-1).').^(powers - deriv) .* derivativeScale;
        Y(:, 1:halfWindow) = (leftEval * leftCoefficients(deriv+1:end, :)).';
        Y(:, end-halfWindow+1:end) = (rightEval * rightCoefficients(deriv+1:end, :)).';
    end
end
