function ids = externalGroupIDs(metadata, numExternal, numFitted)
    %externalGroupIDs - Group labels for the rows of an external nuisance block
    %   IDS = externalGroupIDs(METADATA,NEXT,NFIT) returns one identifier per
    %   external row (Metadata.XExternal), used by EPO and grouped GLSW to
    %   take within-group variation, or [] when none is given.
    %
    %   Metadata.ExternalSampleIDs names the external rows explicitly.
    %   The older Metadata.SampleIDs is used when its length matches the
    %   external rows; when it matches only the NFIT spectra being fitted
    %   (SpectralData supplies those IDs) it describes them and is ignored.
    %   Any other length raises patworks:projection:SampleIDsSize.
    ids = [];
    if isfield(metadata, 'ExternalSampleIDs') && ~isempty(metadata.ExternalSampleIDs)
        ids = metadata.ExternalSampleIDs;
        if ~isvector(ids) || numel(ids) ~= numExternal
            error('patworks:projection:SampleIDsSize', ...
                'ExternalSampleIDs must contain one identifier per external row.');
        end
    elseif isfield(metadata, 'SampleIDs') && ~isempty(metadata.SampleIDs)
        candidate = metadata.SampleIDs;
        if isvector(candidate) && numel(candidate) == numExternal
            ids = candidate;
        elseif ~(isvector(candidate) && numel(candidate) == numFitted)
            error('patworks:projection:SampleIDsSize', ...
                'SampleIDs must contain one identifier per external row (or use ExternalSampleIDs).');
        end
    end
    ids = ids(:);
end
