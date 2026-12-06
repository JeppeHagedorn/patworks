function [indices, details] = selectSamples(X, count, options)
    %selectSamples - Pick a representative subset of samples (Kennard-Stone or DUPLEX)
    %   [I, DETAILS] = patworks.modelSelection.selectSamples(X, K) picks K rows
    %   of X that cover the spectral space evenly: Kennard-Stone starts with
    %   the two most distant spectra and repeatedly adds the spectrum farthest
    %   from those already chosen (Kennard and Stone 1969, Technometrics). I
    %   holds the chosen rows in ascending order. Use it to choose which
    %   samples to send for reference analysis, or to split a data set into
    %   calibration and test sets that span the same range; use makeSplits for
    %   cross-validation folds and nextReferenceSample to add samples one at a
    %   time to an existing model.
    %
    %   Inputs:
    %       X - spectra or scores (rows = samples); distances are Euclidean
    %       K - number of rows (or groups) to select
    %
    %   Options:
    %       Method       - "kennard-stone" (default) or "duplex" (Snee 1977:
    %                      alternately picks calibration and test samples, so both
    %                      sets cover the space; DETAILS.TestIndices is the test set)
    %       Groups       - group per row; whole groups are selected, using the mean
    %                      spectrum of each group (K then counts groups)
    %       IncludedRows - candidate rows (indices or mask; default all); must
    %                      include or exclude whole groups
    %       Scale        - divide each variable by its standard deviation before
    %                      computing distances (default false: centered only)
    %
    %   Result (DETAILS):
    %       TrainIndices    - the selected rows (same as I)
    %       TestIndices     - eligible rows not selected
    %       SelectionOrder  - selected rows in the order they were picked
    %       Mask, ExcludedIndices, IncludedIndices, UnitSelectionOrder,
    %       NumEligibleUnits, NumSelectedUnits, Center, ColumnScale
    %
    %   Notes:
    %       Kennard-Stone picks extreme spectra first, so the selected set holds
    %       the outliers and the remaining (test) samples are interior: a test
    %       error from such a split is optimistic. Preprocess or project X first
    %       if raw spectral distance is not what matters (e.g. use PCA scores).
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       idx = patworks.modelSelection.selectSamples(cal.X, 15);
    %       patworks.plot.spectra(cal.rows(idx));
    %
    %   See also nextReferenceSample, selectAssayBatch, makeSplits,
    %       patworks.metrics.spectralDistance

    arguments
        X {mustBeNumeric, mustBeReal, mustBeFinite, mustBeNonempty}
        count (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative}
        options.Method {mustBeTextScalar, mustBeMember(options.Method, ["kennard-stone", "duplex"])} = "kennard-stone"
        options.Groups = []
        options.IncludedRows = []
        options.Scale (1,1) {mustBeA(options.Scale, 'logical')} = false
    end

    X = patworks.internal.matrix(X);
    sampleCount = size(X, 1);
    eligible = rowIndices(options.IncludedRows, sampleCount);
    [units, unitRows, labels] = selectionUnits(options.Groups, eligible, X);
    unitCount = size(units, 1);
    count = double(count);
    if count > unitCount
        error('patworks:modelSelection:SelectionCount', ...
            'The requested count exceeds the eligible sample/group count.');
    end

    center = zeros(1, size(X, 2));
    spread = ones(1, size(X, 2));
    if unitCount > 0
        center = mean(units, 1);
        units = units - center;
        if options.Scale && unitCount > 1
            spread = std(units, 0, 1);
            spread(spread <= eps) = 1;
            units = units ./ spread;
        end
    end
    if any(~isfinite(units), 'all')
        error('patworks:modelSelection:SelectionNumerics', ...
            'The selection geometry overflowed; rescale the finite inputs.');
    end
    magnitude = max(abs(units), [], 'all');
    if ~isempty(magnitude) && magnitude > 0
        units = units / magnitude;
    end

    geometry = struct('X', units, 'Norms', sum(units.^2, 2), 'Distances', []);
    if 8 * double(unitCount)^2 <= 64e6
        geometry.Distances = max(0, geometry.Norms + geometry.Norms.' - 2 * (units * units.'));
        geometry.Distances(1:unitCount + 1:end) = 0;
    end
    if string(options.Method) == "duplex"
        order = duplexOrder(geometry, count);
    else
        order = coverageOrder(geometry, count);
    end

    rowOrder = vertcat(unitRows{order});
    rowOrder = rowOrder(:);
    indices = sort(rowOrder);
    mask = false(sampleCount, 1);
    mask(indices) = true;
    includedMask = false(sampleCount, 1);
    includedMask(eligible) = true;

    details = struct( ...
        'Method', string(options.Method), 'Mask', mask, ...
        'TrainIndices', indices, 'TestIndices', find(includedMask & ~mask), ...
        'ExcludedIndices', find(~includedMask), 'IncludedIndices', eligible, ...
        'SelectionOrder', rowOrder, 'UnitSelectionOrder', order, ...
        'NumEligibleUnits', unitCount, 'NumSelectedUnits', count, ...
        'GroupLabels', {labels}, 'Scale', options.Scale, ...
        'Center', center, 'ColumnScale', spread, ...
        'DistanceStorageBytes', 8 * numel(geometry.Distances));
end

function rows = rowIndices(value, n)
    if isempty(value)
        rows = (1:n).';
    elseif islogical(value) && isvector(value) && numel(value) == n
        rows = find(value(:));
    elseif isnumeric(value) && isreal(value) && isvector(value) && ...
            all(isfinite(value(:)) & value(:) >= 1 & value(:) <= n & fix(value(:)) == value(:)) && ...
            numel(unique(value)) == numel(value)
        rows = sort(double(value(:)));
    else
        error('patworks:modelSelection:SelectionRows', ...
            'IncludedRows must be distinct original row indices or a full logical mask.');
    end
end

function [centroids, rows, labels] = selectionUnits(groups, eligible, X)
    n = size(X, 1);
    if isempty(groups)
        centroids = X(eligible, :);
        rows = num2cell(eligible);
        labels = eligible;
        return
    end
    valid = isnumeric(groups) || islogical(groups) || isstring(groups) || ...
        iscellstr(groups) || iscategorical(groups);
    if ~valid || ~isvector(groups) || numel(groups) ~= n
        error('patworks:modelSelection:SelectionGroups', ...
            'Groups must contain one finite numeric or nonmissing text label per row.');
    end
    if (isnumeric(groups) && (~isreal(groups) || any(~isfinite(groups), 'all'))) || ...
            (isstring(groups) && any(ismissing(groups), 'all')) || ...
            (iscategorical(groups) && any(isundefined(groups), 'all'))
        error('patworks:modelSelection:SelectionGroups', ...
            'Group labels must be finite and nonmissing.');
    end
    [allLabels, ~, codes] = unique(groups(:), 'stable');
    totals = accumarray(codes, 1);
    includedTotals = accumarray(codes(eligible), 1, [numel(allLabels), 1]);
    if any(includedTotals > 0 & includedTotals ~= totals)
        error('patworks:modelSelection:PartialSelectionGroup', ...
            'IncludedRows must include or exclude every member of each group.');
    end
    selectedUnits = find(includedTotals > 0);
    labels = allLabels(selectedUnits);
    rows = cell(numel(selectedUnits), 1);
    centroids = zeros(numel(selectedUnits), size(X, 2));
    for index = 1:numel(selectedUnits)
        rows{index} = find(codes == selectedUnits(index));
        centroids(index, :) = mean(X(rows{index}, :), 1);
    end
end

function order = coverageOrder(geometry, k)
    n = size(geometry.X, 1);
    order = zeros(k, 1);
    if k == 0
        return
    end
    if k == 1
        [~, order(1)] = max(geometry.Norms);
        return
    end
    order(1:2) = farthestPair(geometry, (1:n).');
    allocated = false(n, 1);
    allocated(order(1:2)) = true;
    nearest = min(distanceColumn(geometry, order(1)), distanceColumn(geometry, order(2)));
    for index = 3:k
        distance = nearest;
        distance(allocated) = -inf;
        [~, chosen] = max(distance);
        order(index) = chosen;
        allocated(chosen) = true;
        nearest = min(nearest, distanceColumn(geometry, chosen));
    end
end

function selected = duplexOrder(geometry, k)
    n = size(geometry.X, 1);
    selected = zeros(k, 1);
    allocated = false(n, 1);
    calNearest = inf(n, 1);
    testNearest = inf(n, 1);
    calCount = min(2, k);
    if calCount == 1
        [~, initial] = max(geometry.Norms);
    elseif calCount == 2
        initial = farthestPair(geometry, (1:n).');
    else
        return
    end
    selected(1:calCount) = initial;
    allocated(initial) = true;
    for value = initial(:).'
        calNearest = min(calNearest, distanceColumn(geometry, value));
    end

    wantedTest = n - k;
    testCount = min(2, wantedTest);
    remaining = find(~allocated);
    if testCount == 1
        local = geometry.X(remaining, :) - mean(geometry.X(remaining, :), 1);
        [~, position] = max(sum(local.^2, 2));
        initialTest = remaining(position);
    elseif testCount == 2
        initialTest = farthestPair(geometry, remaining);
    else
        initialTest = [];
    end
    allocated(initialTest) = true;
    for value = initialTest(:).'
        testNearest = min(testNearest, distanceColumn(geometry, value));
    end

    while calCount < k || testCount < wantedTest
        if calCount < k
            distance = calNearest;
            distance(allocated) = -inf;
            [~, chosen] = max(distance);
            calCount = calCount + 1;
            selected(calCount) = chosen;
            allocated(chosen) = true;
            calNearest = min(calNearest, distanceColumn(geometry, chosen));
        end
        if testCount < wantedTest
            distance = testNearest;
            distance(allocated) = -inf;
            [~, chosen] = max(distance);
            testCount = testCount + 1;
            allocated(chosen) = true;
            testNearest = min(testNearest, distanceColumn(geometry, chosen));
        end
    end
end

function pair = farthestPair(geometry, available)
    best = -inf;
    pair = available(1:2);
    blockSize = 256;
    for first = 1:blockSize:numel(available)
        positions = first:min(first + blockSize - 1, numel(available));
        rowIDs = available(positions);
        if isempty(geometry.Distances)
            distances = max(0, geometry.Norms(rowIDs) + geometry.Norms(available).' - ...
                2 * (geometry.X(rowIDs, :) * geometry.X(available, :).'));
        else
            distances = geometry.Distances(rowIDs, available);
        end
        distances(rowIDs >= available.') = -inf;
        [rowMax, column] = max(distances, [], 2);
        [candidate, position] = max(rowMax);
        if candidate > best
            best = candidate;
            pair = [rowIDs(position); available(column(position))];
        end
    end
end

function distance = distanceColumn(geometry, index)
    if isempty(geometry.Distances)
        distance = sum((geometry.X - geometry.X(index, :)).^2, 2);
    else
        distance = geometry.Distances(:, index);
    end
end
