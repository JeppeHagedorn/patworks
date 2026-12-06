function shifted = fractionalShiftRow(spectrum,shift,paddingMode,padValue)
    %fractionalShiftRow - Shift one spectrum by a fraction of a variable (spline)
    %   A positive SHIFT moves the bands towards higher variable numbers, as
    %   in IndexShift: output variable k takes the spline value at k - SHIFT.
    %   Only positions that fall outside the spectrum are padded, so a zero
    %   shift returns the spectrum unchanged.
    count = numel(spectrum);
    if count < 2
        error('patworks:augmentation:TooFewFeatures', ...
            'FractionalShift requires at least two spectral variables.');
    end
    positions = (0:count-1)-shift;
    shifted = spline(0:count-1,spectrum,positions);
    last = count-1;
    left = positions < 0;
    right = positions > last;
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
            % Reflect the outside positions about the first and last
            % variable (period 2*(p-1)) and read the spline there.
            outside = left | right;
            if any(outside)
                folded = mod(positions(outside),2*last);
                folded(folded > last) = 2*last - folded(folded > last);
                shifted(outside) = spline(0:last,spectrum,folded);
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
