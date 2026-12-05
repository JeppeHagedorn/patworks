function weights = sampleWeights(weights, rows)
    %sampleWeights - Validate optional nonnegative scoring weights
    if isempty(weights)
        weights = ones(rows,1);
        return
    end
    if ~isnumeric(weights) || ~isvector(weights) || ...
            numel(weights) ~= rows || ~isreal(weights) || ...
            any(~isfinite(weights)) || any(weights < 0)
        error('patworks:regression:InvalidSampleWeight', ...
            'SampleWeights must be nonnegative with one value per sample.');
    end
    weights = double(weights(:));
    total = sum(weights);
    if ~isfinite(total) || total<=0
        error('patworks:regression:InvalidSampleWeight', ...
            'SampleWeights must have a finite positive sum.');
    end
end
