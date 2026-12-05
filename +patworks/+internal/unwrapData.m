function [X, y, metadata, source] = unwrapData(X, y, metadata)
    %unwrapData - Split SpectralData into matrix, responses and metadata
    %   [X,Y,M,SOURCE] = unwrapData(X,Y,M) returns X unchanged when it is
    %   numeric (SOURCE = []). For a SpectralData input it returns its
    %   matrix, uses its responses when Y is empty, and merges its metadata
    %   (XAxis, XAxisUnits, SampleIDs) under the explicitly supplied M, which
    %   takes precedence. SOURCE is the SpectralData, so callers can wrap
    %   spectral outputs again.
    %
    %   See also patworks.SpectralData, patworks.internal.wrapOutput
    arguments
        X
        y = []
        metadata (1,1) struct = struct()
    end
    source = [];
    if ~isa(X, 'patworks.SpectralData')
        return
    end
    source = X;
    if isempty(y) && source.NumResponses > 0
        y = source.Y;
    end
    merged = source.metadata();
    names = fieldnames(metadata);
    for k = 1:numel(names)
        merged.(names{k}) = metadata.(names{k});
    end
    metadata = merged;
    X = source.X;
    if isempty(X)
        error('patworks:data:Empty','The SpectralData object holds no spectra.');
    end
end
