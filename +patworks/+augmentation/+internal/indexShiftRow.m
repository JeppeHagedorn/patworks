function shifted = indexShiftRow(spectrum,shift,paddingMode,padValue)
    %indexShiftRow - Apply the pinned Dirac shift and endpoint padding rules
    count = numel(spectrum);
    if paddingMode == "wrap"
        shifted = circshift(spectrum,shift,2);
        return
    end
    shifted = zeros(size(spectrum));
    padCount = abs(shift);
    if shift >= 0
        if shift < count
            shifted(shift+1:end) = spectrum(1:end-shift);
        end
    elseif padCount < count
        shifted(1:end-padCount) = spectrum(padCount+1:end);
    end
    switch paddingMode
        case "zeros"
            return
        case "constant"
            shifted(abs(shifted) < 1e-10) = padValue;
        case "extend"
            if shift >= 0
                shifted(1:min(padCount,count)) = spectrum(1);
            else
                shifted(end-min(padCount,count)+1:end) = spectrum(end);
            end
        case "mirror"
            if shift == 0 || (shift < 0 && padCount >= count)
                error('patworks:augmentation:InvalidMirrorShift', ...
                    'The upstream mirror rule cannot assign this shift to the spectrum.');
            end
            if shift > 0
                extent = min(padCount,count);
                shifted(1:extent) = fliplr(spectrum(1:extent));
            else
                reversed = fliplr(spectrum(1:end-1));
                shifted(end-padCount+1:end) = reversed(1:padCount);
            end
        case "linear"
            if padCount == 0
                return
            end
            if padCount > count
                error('patworks:augmentation:ShiftTooLarge', ...
                    'The upstream linear rule cannot assign a shift longer than the spectrum.');
            end
            fittingCount = min(max(padCount+1,2),count);
            if shift > 0
                shifted(1:padCount) = patworks.augmentation.internal.regressionLine( ...
                    spectrum(1:fittingCount),-padCount:-1);
            else
                shifted(end-padCount+1:end) = patworks.augmentation.internal.regressionLine( ...
                    spectrum(end-fittingCount+1:end),fittingCount:fittingCount+padCount-1);
            end
    end
end
