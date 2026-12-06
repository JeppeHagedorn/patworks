function tf = hasExplicitAxis(metadata)
    %hasExplicitAxis - True when metadata carries a user-supplied feature identity
    %   TF = hasExplicitAxis(M) is true when M has FeatureNames, or an XAxis
    %   that the caller supplied (not one adopted from a SpectralData by
    %   unwrapData, which marks it with XAxisFromData). Models that build a
    %   strict FeatureSchema at fit use it, so a model fitted on SpectralData
    %   still predicts plain matrices of the same width.
    %
    %   See also patworks.internal.unwrapData, patworks.io.FeatureSchema
    arguments
        metadata (1,1) struct
    end
    tf = isfield(metadata, 'FeatureNames') && ~isempty(metadata.FeatureNames);
    if ~tf && isfield(metadata, 'XAxis') && ~isempty(metadata.XAxis)
        tf = ~(isfield(metadata, 'XAxisFromData') && isequal(metadata.XAxisFromData, true));
    end
end
