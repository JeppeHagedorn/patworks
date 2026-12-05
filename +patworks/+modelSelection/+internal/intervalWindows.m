function [windows, starts, width, step, axis, mandatory, excluded] = ...
        intervalWindows(p, width, step, ranges, metadata, mandatorySpec, excludedSpec)
    %intervalWindows - Resolve channel windows, physical ranges, and feature masks
    %   [WINDOWS, STARTS, WIDTH, STEP, AXIS] = intervalWindows(P, W, S, RANGES, META)
    %   resolves 1-based channel windows or closed physical intervals.
    %
    %   [..., MANDATORY, EXCLUDED] = intervalWindows(..., MANDATORYSPEC, EXCLUDEDSPEC)
    %   also validates non-overlapping mandatory and excluded feature specs.

    axis = [];
    if isempty(ranges)
        if isempty(width)
            width = 50;
        end
        if isempty(step)
            step = width;
        end
        if ~isnumeric(step) || ~isreal(step) || ~isscalar(step) || ...
                ~isfinite(step) || step < 1 || fix(step) ~= step
            error('patworks:modelSelection:IntervalStep', ...
                'Step must be a positive integer channel count.');
        end
        if ~isscalar(width)
            error('patworks:modelSelection:IntervalWidth', 'Width must be scalar.');
        end
        starts = 1:double(step):p;
        windows = arrayfun(@(i) i:min(p, i + double(width) - 1), starts(:), 'UniformOutput', false);
    else
        if ~isempty(width) || ~isempty(step) || size(ranges, 2) ~= 2 || ~ismatrix(ranges) || ...
                any(ranges(:, 1) > ranges(:, 2)) || ~all(isfield(metadata, {'XAxis', 'XAxisUnits'}))
            error('patworks:modelSelection:PhysicalIntervals', ...
                'Supply [low high] ranges, Metadata.XAxis and XAxisUnits. Omit channel Width and Step.');
        end
        axis = metadata.XAxis;
        units = metadata.XAxisUnits;
        validUnits = ((isstring(units) && isscalar(units)) || (ischar(units) && isrow(units))) && ...
            ~ismissing(string(units)) && strlength(strtrim(string(units))) > 0;
        if ~isnumeric(axis) || ~isreal(axis) || ~isvector(axis) || numel(axis) ~= p || ...
                any(~isfinite(axis)) || ~validUnits
            error('patworks:modelSelection:PhysicalIntervals', ...
                'Supply a finite monotone physical axis and one unit name.');
        end
        axis = reshape(double(axis), 1, []);
        spacing = diff(axis);
        if ~(all(spacing > 0) || all(spacing < 0))
            error('patworks:modelSelection:PhysicalIntervals', ...
                'Supply a strictly increasing or decreasing physical axis.');
        end
        nRanges = size(ranges, 1);
        windows = cell(nRanges, 1);
        starts = zeros(nRanges, 1);
        axisMin = min(axis);
        axisMax = max(axis);
        for j = 1:nRanges
            windows{j} = find(axis >= ranges(j, 1) & axis <= ranges(j, 2));
            if isempty(windows{j}) || ranges(j, 1) < axisMin || ranges(j, 2) > axisMax
                error('patworks:modelSelection:PhysicalIntervals', ...
                    'Range %d must lie on the measured axis and contain a channel.', j);
            end
            starts(j) = windows{j}(1);
        end
    end

    if nargout > 5 || nargin >= 6
        if nargin < 6
            mandatorySpec = [];
        end
        if nargin < 7
            excludedSpec = [];
        end
        mandatory = resolveFeatureMask(mandatorySpec, p);
        excluded = resolveFeatureMask(excludedSpec, p);
        if ~isempty(intersect(mandatory, excluded))
            error('patworks:modelSelection:IntervalFeatures', ...
                'MandatoryFeatures and ExcludedFeatures cannot overlap.');
        end
    end
end

function indices = resolveFeatureMask(value, p)
    if isempty(value)
        indices = [];
    elseif islogical(value) && isvector(value) && numel(value) == p
        indices = find(value(:).');
    elseif isnumeric(value) && isreal(value) && isvector(value) && ...
            all(isfinite(value(:)) & value(:) >= 1 & value(:) <= p & fix(value(:)) == value(:))
        indices = unique(double(value(:).'));
    else
        error('patworks:modelSelection:IntervalFeatures', ...
            'Feature specifications must be original indices or full logical masks.');
    end
end
