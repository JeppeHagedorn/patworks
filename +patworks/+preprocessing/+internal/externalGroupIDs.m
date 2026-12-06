function ids = externalGroupIDs(metadata, numExternal, numFitted)
    %externalGroupIDs - Group labels for the rows of an external nuisance block
    %   IDS = externalGroupIDs(METADATA,NEXT,NFIT) returns one identifier per
    %   external row (Metadata.XExternal), used by EPO and grouped GLSW to
    %   take within-group variation, or [] when none is given.
    %
    %   Metadata.ExternalSampleIDs names the external rows explicitly.
    %   The older Metadata.SampleIDs is used only when ExternalSampleIDs is
    %   absent, its length equals the NEXT external rows and NEXT differs
    %   from the NFIT spectra being fitted. When it has NFIT entries it
    %   describes the fitted spectra (a SpectralData supplies those IDs) and
    %   is ignored, even if NEXT equals NFIT. Any other length raises
    %   patworks:preprocessing:SampleIDsSize.
    %
    %   See also patworks.preprocessing.internal.warnSingletonGroups
    ids = [];
    if isfield(metadata, 'ExternalSampleIDs') && ~isempty(metadata.ExternalSampleIDs)
        ids = metadata.ExternalSampleIDs;
        if ~isvector(ids) || numel(ids) ~= numExternal
            error('patworks:preprocessing:SampleIDsSize', ...
                'ExternalSampleIDs must contain one identifier per external row.');
        end
    elseif isfield(metadata, 'SampleIDs') && ~isempty(metadata.SampleIDs)
        candidate = metadata.SampleIDs;
        if isvector(candidate) && numel(candidate) == numFitted
            % IDs of the fitted spectra, not labels of the external rows
        elseif isvector(candidate) && numel(candidate) == numExternal
            ids = candidate;
        else
            error('patworks:preprocessing:SampleIDsSize', ...
                'SampleIDs must contain one identifier per external row (or use ExternalSampleIDs).');
        end
    end
    ids = ids(:);
end
