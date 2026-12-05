function metadata = stripAxisMetadata(metadata, featureNames)
    %stripAxisMetadata - Remove spectral XAxis and assign latent feature names
    if isfield(metadata, 'XAxis')
        metadata = rmfield(metadata, 'XAxis');
    end
    metadata.FeatureNames = featureNames;
end
