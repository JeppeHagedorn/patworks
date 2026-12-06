function text = formatValue(value)
    %formatValue - Compact number for cards and labels, with a true minus sign
    %   Three significant figures below 1000 (1.84, 0.0312), whole numbers
    %   from 999.5 up (1000, 1834; never "1e+03"), and "NaN" for missing
    %   values. A value just below 1 in magnitude (R² = 0.9996) gets more
    %   precision until it no longer reads as exactly 1.
    if ~isfinite(value)
        text = string(value);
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
