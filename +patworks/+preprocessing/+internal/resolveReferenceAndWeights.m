function [reference, weights] = resolveReferenceAndWeights(X, method, suppliedReference, suppliedWeights)
    %resolveReferenceAndWeights - Resolve reference spectrum and wavelength weights
    nFeatures = size(X, 2);
    if isempty(suppliedReference)
        if method == "mean"
            reference = mean(X, 1);
        else
            reference = median(X, 1);
        end
    elseif numel(suppliedReference) ~= nFeatures
        error('patworks:preprocessing:ReferenceSize', ...
            'Reference must contain one value per spectral variable.');
    else
        reference = suppliedReference;
    end

    if isempty(suppliedWeights)
        weights = ones(1, nFeatures);
    elseif numel(suppliedWeights) ~= nFeatures
        error('patworks:preprocessing:WeightsSize', ...
            'Weights must contain one value per spectral variable.');
    else
        weights = suppliedWeights;
    end
end
