function d = normalizationDetails(raw, divisor, indices)
    %normalizationDetails - Record the quantities used by a row normalizer
    d.RawDivisor = raw;
    d.Divisor = divisor;
    d.Indices = indices;
    d.Action = repmat("divide", numel(raw), 1);
    d.Reason = strings(numel(raw), 1);
end
