function [report, Y] = normalizationReport(fitted, X, options)
    %normalizationReport - Inspect the normalization of individual spectra
    %   [R, Y] = patworks.preprocessing.normalizationReport(FITTED, X, ...)
    %   reports each scan's computed and applied divisor, band set, and QC
    %   review reason for a fitted row normalizer or Pipeline Step=K.
    %
    %   See also patworks.Pipeline, patworks.preprocessing.BandNormalizer,
    %       patworks.preprocessing.PQN
    arguments
        fitted
        X {mustBeNumeric, mustBeReal, mustBeNonempty}
        options.ScanIDs = []
        options.Metadata (1,1) struct = struct()
        options.Step (1,1) double {mustBeNonnegative, mustBeInteger, mustBeFinite} = 0
        options.AbsDivisorLimits (1,2) double {mustBeNonnegative, mustBeReal} = [0, Inf]
    end

    limits = options.AbsDivisorLimits;
    if ~isfinite(limits(1)) || isnan(limits(2)) || limits(1) > limits(2)
        error('patworks:scale:NormalizationLimits', ...
            'Use increasing absolute divisor limits [low high].');
    end

    [fitted, X, meta] = resolveNormalizerStep(fitted, X, options.Step, options.Metadata);
    if ~ismatrix(X) || issparse(X) || size(X, 2) ~= fitted.NumFeaturesIn
        error('patworks:FeatureMismatch', ...
            'Supply a full scans-by-bands matrix matching the fitted width.');
    end

    X = double(X);
    nScans = size(X, 1);
    row = (1:nScans).';
    ids = resolveScanIds(options.ScanIDs, row);
    [axis, names, units] = bandMetadata(meta, fitted, size(X, 2));

    % Substitute zeros for nonfinite rows during batch evaluation, then mark rejected.
    invalid = any(~isfinite(X), 2);
    X(invalid, :) = 0;
    [Y, d] = fitted.normalizeRows(X);
    d.RawDivisor(invalid) = NaN;
    d.Divisor(invalid) = NaN;
    d.Reason(invalid) = "nonfinite input";
    d.Action(invalid) = "reject";
    Y(invalid, :) = NaN;

    divide = (d.Action == "divide");
    outside = abs(d.Divisor) < limits(1) | abs(d.Divisor) > limits(2);
    d.Reason = addReason(d.Reason, divide & d.Divisor == 0, "zero divisor");
    d.Reason = addReason(d.Reason, divide & ~isfinite(d.Divisor), "nonfinite divisor");
    d.Reason = addReason(d.Reason, divide & outside, "outside divisor limits");
    d.Reason = addReason(d.Reason, divide & any(~isfinite(Y), 2), "nonfinite normalized output");

    [bandSets, bandSet] = bandTable(d, axis, names, invalid);
    scans = table( ...
        row, ids(:), bandSet, d.RawDivisor, d.Divisor, d.Action, d.Reason ~= "", d.Reason, ...
        VariableNames=["OriginalRow", "ScanID", "BandSet", "RawDivisor", ...
            "Divisor", "Action", "NeedsReview", "Reason"]);
    if isfield(d, 'Factor1')
        scans.Amplitude = d.Factor1;
        scans.ScaledSpread = d.Factor2;
        scans.Amplitude(invalid) = NaN;
        scans.ScaledSpread(invalid) = NaN;
    end

    report = struct('Method', string(class(fitted)), 'Step', options.Step, ...
        'Scans', scans, 'BandSets', bandSets, 'XAxisUnits', units, 'AbsDivisorLimits', limits);
end

function [fitted, X, meta] = resolveNormalizerStep(fitted, X, step, meta)
    if isa(fitted, 'patworks.Pipeline')
        if step < 1 || step > numel(fitted.Steps)
            error('patworks:scale:NormalizationStep', ...
                'Select a normalization step by its one-based pipeline position.');
        end
        if step > 1
            [X, meta] = fitted.transformThrough(X, step - 1, Metadata=meta);
        elseif ~fitted.IsFitted
            error('patworks:NotFitted', 'Fit the pipeline before inspecting it.');
        end
        fitted = fitted.Steps{step};
    elseif step ~= 0
        error('patworks:scale:NormalizationStep', ...
            'Step is only used with a fitted pipeline.');
    end
    if ~isscalar(fitted) || ~isa(fitted, 'patworks.Transformer')
        error('patworks:scale:NormalizationMethod', ...
            'Select a transformer that divides each spectrum by a scalar.');
    end
    if ~fitted.IsFitted
        error('patworks:NotFitted', 'Fit the normalization transformer first.');
    end
end

function ids = resolveScanIds(ids, defaultRow)
    if isempty(ids)
        ids = defaultRow;
    elseif ischar(ids) && isrow(ids)
        ids = string(ids);
    end
    if ~isvector(ids) || numel(ids) ~= numel(defaultRow)
        error('patworks:scale:NormalizationIDs', ...
            'Provide one scan identifier per input row.');
    end
end

function reasons = addReason(reasons, rows, message)
    existing = rows & (reasons ~= "");
    reasons(rows & ~existing) = message;
    reasons(existing) = reasons(existing) + ", " + message;
end

function [sets, bandSet] = bandTable(d, axis, names, invalid)
    bandSet = zeros(numel(invalid), 1);
    if islogical(d.Indices)
        [masks, ~, group] = unique(d.Indices(~invalid, :), 'rows', 'stable');
        indices = arrayfun(@(k) find(masks(k, :)), (1:size(masks, 1)).', UniformOutput=false);
        bandSet(~invalid) = group;
    else
        indices = {reshape(d.Indices, 1, [])};
        bandSet(~invalid) = 1;
    end
    coordinates = cell(size(indices));
    labels = cell(size(indices));
    weights = cell(size(indices));
    for k = 1:numel(indices)
        bands = indices{k};
        if ~isempty(axis)
            coordinates{k} = axis(bands);
        end
        if ~isempty(names)
            labels{k} = names(bands);
        end
        if isfield(d, 'Weights')
            weights{k} = reshape(d.Weights(bands), 1, []);
        end
    end
    sets = table( ...
        (1:numel(indices)).', indices, coordinates, labels, weights, ...
        VariableNames=["BandSet", "Indices", "Coordinates", "FeatureNames", "Weights"]);
end

function [axis, names, units] = bandMetadata(meta, fitted, width)
    axis = [];
    names = strings(1, 0);
    units = "";
    if isfield(meta, 'XAxis') && ~isempty(meta.XAxis)
        validateattributes(meta.XAxis, {'numeric'}, {'real', 'finite', 'vector', 'numel', width});
        axis = reshape(double(meta.XAxis), 1, []);
    end
    if isprop(fitted, 'XAxis') && ~isempty(fitted.XAxis)
        if ~isempty(axis) && ~isequal(axis, fitted.XAxis)
            error('patworks:scale:NormalizationAxis', ...
                'The supplied axis differs from the fitted axis.');
        end
        axis = fitted.XAxis;
    end
    if isfield(meta, 'FeatureNames') && ~isempty(meta.FeatureNames)
        names = reshape(string(meta.FeatureNames), 1, []);
        if numel(names) ~= width
            error('patworks:scale:NormalizationAxis', ...
                'Provide one feature name per input band.');
        end
    end
    if isfield(meta, 'XAxisUnits')
        units = string(meta.XAxisUnits);
        mustBeTextScalar(units);
    end
end
