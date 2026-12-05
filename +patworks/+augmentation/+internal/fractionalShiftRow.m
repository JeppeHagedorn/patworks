function shifted = fractionalShiftRow(spectrum,shift,paddingMode,padValue)
    %fractionalShiftRow - Apply the pinned spline and endpoint padding rules
    count = numel(spectrum);
    if count < 2
        error('patworks:augmentation:TooFewFeatures', ...
            'FractionalShift requires at least two spectral variables.');
    end
    positions = (0:count-1)+shift;
    shifted = spline(0:count-1,spectrum,positions);
    left = positions < 0;
    right = positions >= count-1;
    leftCount = nnz(left);
    rightCount = nnz(right);
    switch paddingMode
        case "zeros"
            shifted(left | right) = 0;
        case "constant"
            shifted(left | right) = padValue;
        case "extend"
            shifted(left) = spectrum(1);
            shifted(right) = spectrum(end);
        case "mirror"
            if leftCount > 0
                reflected = repmat(fliplr(spectrum(2:end)),1,ceil(leftCount/(count-1)));
                shifted(left) = reflected(1:leftCount);
            end
            if rightCount > 0
                reflected = repmat(fliplr(spectrum(1:end-1)),1,ceil(rightCount/(count-1)));
                shifted(right) = reflected(1:rightCount);
            end
        case "linear"
            fittingCount = min(5,count);
            if leftCount > 0
                shifted(left) = patworks.augmentation.internal.regressionLine( ...
                    spectrum(1:fittingCount),-leftCount:-1);
            end
            if rightCount > 0
                shifted(right) = patworks.augmentation.internal.regressionLine( ...
                    spectrum(end-fittingCount+1:end),fittingCount:fittingCount+rightCount-1);
            end
    end
end
