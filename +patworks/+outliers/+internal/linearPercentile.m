function value = linearPercentile(values, probability)
    %linearPercentile - Match the linear NumPy percentile of a vector
    values = sort(values(:));
    if isempty(values) || any(isnan(values))
        value = NaN;
        return
    end
    position = 1+(numel(values)-1)*probability;
    left = floor(position);
    right = ceil(position);
    fraction = position-left;
    if fraction < 0.5
        value = values(left)+(values(right)-values(left))*fraction;
    else
        value = values(right)-(values(right)-values(left))*(1-fraction);
    end
end
