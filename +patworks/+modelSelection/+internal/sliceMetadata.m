function out = sliceMetadata(baseMetadata, sampleMetadata, rows, fourthArg, overlapId, sizeId)
    %sliceMetadata - Validate sample-aligned metadata or slice rows into metadata
    %   NAMES = sliceMetadata(META, SMETA, [], N) validates that META and
    %   SMETA have disjoint fields and each SMETA field has N rows,
    %   returning field names NAMES as a cell column.
    %
    %   MERGED = sliceMetadata(META, SMETA, ROWS, NAMES) copies rows ROWS
    %   from each field in NAMES of SMETA onto META.

    if isempty(rows) && isnumeric(fourthArg)
        nSamples = fourthArg;
        if nargin < 5 || strlength(overlapId) == 0
            overlapId = 'patworks:modelSelection:MetadataOverlap';
        end
        if nargin < 6 || strlength(sizeId) == 0
            sizeId = 'patworks:modelSelection:SampleMetadataSize';
        end
        sampleNames = fieldnames(sampleMetadata);
        if ~isempty(intersect(sampleNames, fieldnames(baseMetadata)))
            error(overlapId, 'Metadata and SampleMetadata must use different field names.');
        end
        for k = 1:numel(sampleNames)
            field = sampleNames{k};
            if size(sampleMetadata.(field), 1) ~= nSamples
                error(sizeId, 'SampleMetadata.%s must have one row per sample.', field);
            end
        end
        out = sampleNames;
        return
    end

    if nargin < 4
        sampleNames = fieldnames(sampleMetadata);
    else
        sampleNames = fourthArg;
    end
    out = baseMetadata;
    for k = 1:numel(sampleNames)
        field = sampleNames{k};
        value = sampleMetadata.(field);
        if ismatrix(value)
            out.(field) = value(rows, :);
        else
            subscripts = repmat({':'}, 1, ndims(value));
            subscripts{1} = rows;
            out.(field) = value(subscripts{:});
        end
    end
end
