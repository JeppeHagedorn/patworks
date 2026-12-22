function tf = leadingImputer(steps)
    % True when the exported stages start with a fitted imputer, the only
    % stage whose generated code accepts NaN for a missing channel (Inf
    % is refused there as everywhere else).
    tf = ~isempty(steps) && steps(1).Kind=="row" && string(steps(1).Offset)=="impute";
end
