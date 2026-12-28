function text = amountText(amount, unit, name)
    %amountText - An improvement for a sentence
    %   TEXT = amountText(AMOUNT, UNIT) writes "1 percentage point" or "1.3
    %   percentage points" for the unit "%", "0.1 mg/L" for another unit, and the
    %   number alone without a unit. The number has at most three digits, or six
    %   if it is a whole number.
    %
    %   TEXT = amountText(AMOUNT, UNIT, NAME) adds the response: "1 percentage
    %   point of Yield", or "1 in Taste" without a unit.
    %
    %   See also suggestionText, valueText
    number = string(sprintf('%.3g', amount));
    if amount == round(amount) && abs(amount) < 1e6 || abs(amount) >= 1000
        number = string(sprintf('%.0f', amount));
    end
    text = number;
    if unit == "%"
        text = number + " percentage points";
        if number == "1", text = "1 percentage point"; end
    elseif unit ~= ""
        text = number + " " + unit;
    end
    if nargin < 3, return; end
    if unit == ""
        text = text + " in " + name;
    else
        text = text + " of " + name;
    end
end
