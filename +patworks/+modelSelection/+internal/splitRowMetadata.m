function [X, y, metadata, sampleMetadata, source] = splitRowMetadata(X, y, metadata, sampleMetadata, model)
    %splitRowMetadata - Unwrap SpectralData and route per-row metadata to fold slicing
    %   [X,Y,M,SM,SOURCE] = splitRowMetadata(X,Y,M,SM) is called once at the
    %   entry of every cross-validation, search and resampling engine.
    %
    %   - A SpectralData X is unwrapped (patworks.internal.unwrapData): X
    %     becomes its matrix and its axis, units and SampleIDs are merged
    %     under the explicit metadata M. An empty Y becomes the class labels
    %     when MODEL (an unfitted template, optional) is a classifier
    %     (patworks.internal.dataResponses), else D.Y. Without MODEL, the
    %     class labels are used only when D has a class column and no
    %     numeric responses.
    %   - Per-row fields of M (SampleIDs, and any column vector with one
    %     entry per row of X) are moved to SM, the sample metadata that the engines slice
    %     to the training and test rows of each fold or resample. A field
    %     already in SM wins over the one in M.
    %   - Per-variable and external fields (XAxis, XAxisUnits, FeatureNames,
    %     FeatureUnits, XExternal, ExternalSampleIDs, XSource, YSource,
    %     XReference, ...) and matrices stay in M and reach every fold whole.
    %     So does every field whose name starts with "External" (the labels
    %     and temperatures of the XExternal rows, e.g. ExternalTemperature),
    %     even when the external block happens to have as many rows as X.
    %
    %   This keeps axis-unit preprocessing (RangeSelector, PeakNormalizer, ...)
    %   identical between fit(pipe, D) and crossValidate(pipe, D), and
    %   keeps the sample IDs aligned with the rows of each fold.
    %
    %   See also patworks.internal.unwrapData,
    %       patworks.modelSelection.internal.sliceMetadata
    arguments
        X
        y
        metadata (1,1) struct = struct()
        sampleMetadata (1,1) struct = struct()
        model = []
    end
    if isempty(y) && isa(X, 'patworks.SpectralData')
        if ~isempty(model)
            y = patworks.internal.dataResponses(model, X, y);
        elseif X.NumResponses == 0 && X.hasClassLabels()
            y = X.classLabels();
        end
    end
    [X, y, metadata, source] = patworks.internal.unwrapData(X, y, metadata);
    if isempty(X) || ~(isnumeric(X) || islogical(X))
        return
    end
    rows = size(X, 1);
    names = fieldnames(metadata);
    for k = 1:numel(names)
        name = names{k};
        value = metadata.(name);
        if ~isRowField(name, value, rows)
            continue
        end
        if ~isfield(sampleMetadata, name)
            if isvector(value) && ~istable(value)
                value = reshape(value, [], 1);
            end
            sampleMetadata.(name) = value;
        end
        metadata = rmfield(metadata, name);
    end
end

function tf = isRowField(name, value, rows)
    persistent wholeFields
    if isempty(wholeFields)
        wholeFields = ["XAxis", "XAxisUnits", "XAxisFromData", "FeatureNames", ...
            "FeatureUnits", "AxisUnit", "XExternal", "ExternalSampleIDs", ...
            "XSource", "YSource", "XReference", "SourceMetadata", "SourceShapes", ...
            "PairedView", "Branches", "BranchSlices"];
    end
    if any(name == wholeFields) || startsWith(name, "External") || rows < 2
        tf = false;
    elseif name == "SampleIDs"
        tf = isvector(value) && numel(value) == rows;
    else
        % One entry per row: a column vector (matrices such as a reference
        % block stay whole, as before; pass them in SampleMetadata to slice)
        tf = ismatrix(value) && size(value, 1) == rows && size(value, 2) == 1;
    end
end
