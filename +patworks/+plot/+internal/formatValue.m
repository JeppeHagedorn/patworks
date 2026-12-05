function text = formatValue(value)
    %formatValue - Compact number for cards and labels, with a true minus sign
    %   Three significant figures below 1000 (1.84, 0.0312), whole numbers
    %   above (1834), and "NaN" for missing values.
    if ~isfinite(value)
        text = string(value);
    elseif abs(value) >= 1000
        text = string(sprintf('%.0f', value));
    else
        text = string(sprintf('%.3g', value));
    end
    text = replace(text, "-", char(8722));
end
