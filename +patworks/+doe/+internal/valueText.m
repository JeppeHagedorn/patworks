function text = valueText(values, width, unit)
    %valueText - A result, or a range of results, for a sentence
    %   TEXT = valueText(VALUE, WIDTH, UNIT) writes one number with its unit, as
    %   in "89.4 %". WIDTH says how exactly the number is known, such as the width
    %   of its range or the scatter of one run: it gives the number of decimals,
    %   a tenth of the leading digit of WIDTH. Without a usable WIDTH (NaN or 0)
    %   four digits are shown. An empty UNIT is left out.
    %
    %   TEXT = valueText([LOW HIGH], WIDTH, UNIT) writes "88.1 to 91.0 %".
    %
    %   See also suggestionText, amountText
    if isfinite(width) && width > 0
        decimals = min(max(1 - floor(log10(width)), 0), 12);
        words = compose("%." + decimals + "f", round(values(:), decimals) + 0);   % + 0: no -0
    else
        words = compose("%.4g", values(:));
    end
    text = strjoin(words, " to ");
    if unit ~= "", text = text + " " + unit; end
end
