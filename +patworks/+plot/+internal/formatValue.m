function text = formatValue(value)
    %formatValue - Compact number for cards and labels, with a true minus sign
    %   Three significant figures below 1000 (1.84, 0.0312), whole numbers
    %   from 999.5 up (1000, 1834; never "1e+03"). A value just below 1 in
    %   magnitude (R² = 0.9996) gets more precision until it no longer
    %   reads as exactly 1.
    %
    %   A value that is not defined (NaN: a slope from one sample, R² of a
    %   constant reference) reads "n/a" and an infinite one "∞" or "−∞".
    %   The text is never a missing string, so it can be joined, passed to
    %   sprintf and drawn as it is.
    if isnan(value)
        text = "n/a";
        return
    elseif isinf(value)
        text = string(char(8734));
        if value < 0
            text = char(8722) + text;
        end
        return
    elseif abs(value) >= 999.5
        text = string(sprintf('%.0f', value));
    else
        text = string(sprintf('%.3g', value));
        precision = 3;
        while abs(value) < 1 && abs(str2double(text)) == 1 && precision < 6
            precision = precision + 1;
            text = string(sprintf('%.*g', precision, value));
        end
    end
    text = replace(text, "-", char(8722));
end
