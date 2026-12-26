function shifted = indexShiftRow(spectrum,shift,paddingMode,padValue)
    %indexShiftRow - Shift one spectrum by whole variables and pad the vacated end
    %   A positive SHIFT moves the data towards higher variable numbers. A
    %   zero shift returns the spectrum unchanged in every mode. Only the
    %   vacated positions are padded; values inside the spectrum, zeros
    %   included, are never replaced.
    count = numel(spectrum);
    if shift == 0
        shifted = spectrum;
        return
    end
    if paddingMode == "wrap"
        shifted = circshift(spectrum,shift,2);
        return
    end
    if paddingMode == "mirror"
        % Reflect the outside positions about the first and last variable
        % (period 2*(p-1)), as fractionalShiftRow does.
        last = count-1;
        if last == 0
            shifted = spectrum;
            return
        end
        positions = mod((0:last)-shift,2*last);
        beyond = positions > last;
        positions(beyond) = 2*last-positions(beyond);
        shifted = spectrum(positions+1);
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
            extent = min(padCount,count);
            if shift > 0
                shifted(1:extent) = padValue;
            else
                shifted(end-extent+1:end) = padValue;
            end
        case "extend"
            if shift >= 0
                shifted(1:min(padCount,count)) = spectrum(1);
            else
                shifted(end-min(padCount,count)+1:end) = spectrum(end);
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
