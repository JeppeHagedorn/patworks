function [Y, d] = flatNormalization(Y, d, rows, policy)
    %flatNormalization - Describe the configured result for flat spectra
    d.Divisor(rows) = NaN;
    d.Reason(rows) = "zero or unresolved spread on selected bands";
    if policy == "error"
        d.Action(rows) = "reject";
        Y(rows, :) = NaN;
    else
        d.Action(rows) = "return zeros";
        Y(rows, :) = 0;
    end
end
