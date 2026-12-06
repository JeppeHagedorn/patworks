function [X, y, metadata, source] = unwrapData(X, y, metadata, responseWidth)
    %unwrapData - Split SpectralData into matrix, responses and metadata
    %   [X,Y,M,SOURCE] = unwrapData(X,Y,M) returns X unchanged when it is
    %   numeric (SOURCE = []). For a SpectralData input it returns its
    %   matrix, uses its responses when Y is empty, and merges its metadata
    %   (XAxis, XAxisUnits, SampleIDs) under the explicitly supplied M, which
    %   takes precedence. M.XAxisFromData is true when the axis came from the
    %   SpectralData rather than from M. SOURCE is the SpectralData, so callers can wrap
    %   spectral outputs again. This is the fit form: stored responses are
    %   adopted as they are (rows with NaN are the estimator's business).
    %
    %   [X,Y,M,SOURCE] = unwrapData(X,Y,M,WIDTH) is the form for predict,
    %   transform, diagnostics and score: the stored responses are adopted
    %   only when every value is finite and they have WIDTH columns (WIDTH =
    %   NaN, or 0 for an unfitted model, accepts any width). Otherwise Y stays empty, so unassayed rows
    %   or a model fitted on a subset of the responses can still be
    %   diagnosed; callers that need responses raise patworks:estimator:MissingResponses.
    %
    %   See also patworks.SpectralData, patworks.internal.wrapOutput
    arguments
        X
        y = []
        metadata (1,1) struct = struct()
        responseWidth double = []
    end
    source = [];
    if ~isa(X, 'patworks.SpectralData')
        return
    end
    source = X;
    if isempty(y) && source.NumResponses > 0
        stored = source.Y;
        if isempty(responseWidth)
            y = stored;
        elseif all(isfinite(stored), 'all') && ...
                (isnan(responseWidth) || responseWidth < 1 || ...
                size(stored, 2) == responseWidth)
            y = stored;
        end
    end
    merged = source.metadata();
    % Mark an adopted axis, so strict feature-schema guards are built only
    % from an axis the user supplied (patworks.internal.hasExplicitAxis).
    merged.XAxisFromData = ~isfield(metadata, 'XAxis');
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
