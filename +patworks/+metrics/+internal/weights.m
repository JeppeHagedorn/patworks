function [weights,total] = weights(value,count)
    %WEIGHTS - Validate one nonnegative finite weight per sample
    if isempty(value)
        weights = ones(count,1);
    elseif ~isnumeric(value) || ~isreal(value) || ~isvector(value) || ...
            numel(value)~=count || any(~isfinite(value)) || any(value<0)
        error('patworks:metrics:InvalidWeights', ...
            'SampleWeights must contain one finite nonnegative numeric weight per sample.');
    else
        weights = double(value(:));
    end
    total = sum(weights);
    if ~isfinite(total) || total<=0
        error('patworks:metrics:InvalidWeights', ...
            'SampleWeights must have a finite positive sum.');
    end
end
