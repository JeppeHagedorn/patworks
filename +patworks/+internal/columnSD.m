function [sd, constant] = columnSD(X)
    %columnSD - Sample SD of every column for autoscaling, 1 for a constant one
    %   [SD,CONSTANT] = columnSD(X) returns std(X,0,1) with the entries of
    %   constant columns (and any SD of exactly 0) set to 1; CONSTANT marks
    %   the constant columns. std alone does not detect them: the mean of
    %   repeated values such as 0.1 is off by rounding, so the SD is about
    %   eps times the value instead of 0, and dividing by it turns a channel
    %   without information into one of unit size.
    sd = std(X, 0, 1);
    % Only columns with an SD that small can be constant: compare those.
    constant = sd <= sqrt(eps(class(sd))) * abs(X(1, :));
    constant(constant) = all(X(:, constant) == X(1, constant), 1);
    sd(constant | sd == 0) = 1;
end
