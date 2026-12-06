function splits = makeSplits(sampleCount, options)
    %makeSplits - Create cross-validation folds or a test split of the sample rows
    %   SPLITS = patworks.modelSelection.makeSplits(N, Method=M, NumFolds=K)
    %   divides the rows 1..N into training and test sets and returns a struct
    %   array with one element per fold: TrainIndices and TestIndices (column
    %   vectors of row numbers). Pass it as Splits=SPLITS to crossValidate,
    %   plsPathSearch, gridSearch and the other searches, so that every model
    %   is judged on the same folds. The design is reproducible (Seed) and the
    %   global random state is not touched. Use patworks.plot.splits to check
    %   a design and patworks.plot.cvSchemes to compare several.
    %
    %   Methods (M):
    %       "kfold"      - shuffled folds of nearly equal size (default); "random"
    %                      is the same algorithm
    %       "venetian"   - row i goes to fold mod(i-1, K)+1 (blocks of BlockSize
    %                      rows); deterministic, for rows sorted by time or response
    %       "contiguous" - K consecutive blocks in row order
    %       "group"      - whole groups per fold (requires Groups), e.g. batches
    %                      or replicate scans of one specimen
    %       "stratified" - every class spread over all folds (requires Labels)
    %       "loo"        - leave one row (or one group, with Groups) out
    %       "predefined" - fold given by FoldIDs, one per row
    %       "holdout"    - one random test set of TestFraction (NumRepeats > 1 for
    %                      several)
    %       "time"       - forward chaining for rows in time order: train on the
    %                      rows before each test block, never after it
    %       "group-time" - the same with whole batches (Groups in time order)
    %
    %   Options:
    %       Method           - see above (default "kfold")
    %       NumFolds         - number of folds K (default 5)
    %       Seed             - seed of the shuffle (default 2300)
    %       Groups           - group label per row; rows of a group stay together
    %                        (all methods but "time"; for "group-time" the batch,
    %                        in time order)
    %       Labels           - class per row; balances classes over the folds with
    %                        "stratified", "random", "holdout", "contiguous" or
    %                        "venetian" (Classes= is the same option)
    %       NumRepeats       - repeat a shuffled design with new shuffles (default 1)
    %       FoldIDs          - "predefined": fold of each row; other shuffled
    %                        methods: 0 = free, k = lock the row in fold k
    %       BlockSize        - "venetian": rows per blind (default 1)
    %       TestFraction     - "holdout": share of rows or groups in the test set
    %                        (default 0.2)
    %       InitialTrainSize - "time": rows (batches) in the first training set
    %                        (default floor(N / (K + 1)))
    %       TestSize         - "time": rows (batches) per test block (default:
    %                        the rest divided by K)
    %       Gap              - "time": rows (batches) left out between training
    %                        and test (default 0)
    %
    %   Result:
    %       SPLITS(k).TrainIndices, SPLITS(k).TestIndices - row numbers of fold k
    %       SPLITS(k).Repeat, SPLITS(k).Fold - with NumRepeats > 1
    %       SPLITS(k).GapIndices - "group-time": rows left out by Gap
    %
    %   Notes:
    %       Replicate scans of one specimen, or samples of one batch, must share
    %       a Groups label; otherwise the same material is in training and test
    %       and the CV error is too optimistic. "time" designs and holdout do
    %       not test every row, so crossValidate returns no OutOfFoldPredictions
    %       for them. See docs/VALIDATION.md.
    %       Repeats= is a deprecated alias of NumRepeats= (warns once per session).
    %
    %   Example:
    %       d = patworks.datasets.load("glucose");
    %       batch = d.Samples.Batch;
    %       s = patworks.modelSelection.makeSplits(d.NumSamples, Method="group", Groups=batch, NumFolds=5);
    %       patworks.plot.splits(s, d, GroupBy="Batch");
    %
    %   See also crossValidate, nestedValidate, patworks.plot.splits,
    %       patworks.plot.cvSchemes

    arguments
        sampleCount (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeGreaterThanOrEqual(sampleCount, 2)}
        options.Method {mustBeTextScalar, mustBeMember(options.Method, {'kfold', 'random', 'group', 'stratified', 'contiguous', 'venetian', 'loo', 'predefined', 'holdout', 'time', 'group-time'})} = 'kfold'
        options.NumFolds {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeGreaterThanOrEqual(options.NumFolds, 2)} = []
        options.BlockSize (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 1
        options.FoldIDs = []
        options.Groups = []
        options.Labels = []
        options.Classes = []
        options.Seed (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative, mustBeLessThanOrEqual(options.Seed, 4294967295)} = 2300
        options.TestFraction (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeGreaterThan(options.TestFraction, 0), mustBeLessThan(options.TestFraction, 1)} = 0.2
        options.NumRepeats (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive} = 1
        options.Repeats (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBePositive}   % deprecated alias of NumRepeats
        options.InitialTrainSize {mustBeNumeric, mustBeReal, mustBeFinite} = []
        options.TestSize {mustBeNumeric, mustBeReal, mustBeFinite} = []
        options.Gap (1,1) {mustBeNumeric, mustBeReal, mustBeFinite, mustBeInteger, mustBeNonnegative} = 0
    end
    options = patworks.internal.deprecatedOption(options, "Repeats", "NumRepeats", "patworks.modelSelection.makeSplits", 1);
    if ~isempty(options.Classes)
        if ~isempty(options.Labels) && ~isequal(options.Labels, options.Classes)
            error('patworks:arguments:AliasConflict', ...
                'makeSplits: Labels and Classes were both given with different values; use one.');
        end
        options.Labels = options.Classes;
    end

    count = double(sampleCount);
    method = string(options.Method);
    folds = resolveNumFolds(options.NumFolds);
    repeats = double(options.NumRepeats);
    groups = patworks.modelSelection.internal.splitLabelCodes(options.Groups, count, 'Groups');
    labels = patworks.modelSelection.internal.splitLabelCodes(options.Labels, count, 'Labels');

    validateSplitMethodOptions(method, repeats, options);
    if any(method == ["time", "group-time"])
        splits = timeSplits(count, folds, options, groups, labels);
        splits = patworks.modelSelection.internal.validateSplits(splits, count);
        return
    end
    validateNonTimeOptions(method, groups, labels, options);

    if isempty(groups)
        units = (1:count).';
    else
        units = groups;
    end
    unitCount = max(units);
    sizes = accumarray(units, 1, [unitCount, 1]);
    unitLabels = labelsForUnits(labels, units, unitCount);

    if method == "loo" || method == "predefined"
        splits = deterministicSplits(method, units, unitCount, count, folds, options);
        return
    end

    locks = lockedFolds(options.FoldIDs, units, folds);
    stream = RandStream('mt19937ar', 'Seed', double(options.Seed));
    if method == "holdout"
        splits = repmat(emptySplit(), 1, repeats);
        for repeat = 1:repeats
            chosen = holdoutUnits(unitLabels, unitCount, options.TestFraction, stream);
            splits(repeat) = rowSplit(ismember(units, chosen));
        end
    else
        if unitCount < folds
            error('patworks:modelSelection:InvalidSplitSettings', ...
                'NumFolds cannot exceed the number of samples or distinct groups.');
        end
        if ~isempty(unitLabels) && any(accumarray(unitLabels, 1) < folds)
            error('patworks:modelSelection:InsufficientClasses', ...
                'Every class needs at least NumFolds samples or groups.');
        end
        splits = repmat(emptySplit(), 1, folds * repeats);
        for repeat = 1:repeats
            if any(method == ["contiguous", "venetian"])
                assignments = orderedAssignments(unitCount, unitLabels, folds, method, options.BlockSize);
            else
                assignments = foldAssignments(sizes, unitLabels, folds, stream);
            end
            if ~isempty(locks)
                assignments = applyLocks(assignments, locks, unitLabels, folds);
            end
            rowFolds = assignments(units);
            splits((repeat - 1) * folds + (1:folds)) = partitionSplits(rowFolds, folds);
        end
    end

    splits = patworks.modelSelection.internal.validateSplits(splits, count);
    if repeats > 1
        perRepeat = numel(splits) / repeats;
        for index = 1:numel(splits)
            splits(index).Repeat = 1 + floor((index - 1) / perRepeat);
            splits(index).Fold = 1 + mod(index - 1, perRepeat);
        end
    end
end

function folds = resolveNumFolds(numFolds)
    folds = double(numFolds);
    if isempty(folds)
        folds = 5;
    elseif ~isscalar(folds)
        error('patworks:modelSelection:InvalidSplitSettings', 'NumFolds must be scalar.');
    end
end

function validateSplitMethodOptions(method, repeats, options)
    if method ~= "venetian" && options.BlockSize ~= 1
        error('patworks:modelSelection:InvalidSplitSettings', ...
            'BlockSize applies only to venetian blinds.');
    end
    if ~isempty(options.FoldIDs) && any(method == ["time", "group-time", "holdout", "loo"])
        error('patworks:modelSelection:InvalidSplitSettings', ...
            'This method does not accept FoldIDs.');
    end
    if any(method == ["contiguous", "venetian", "predefined", "loo"]) && repeats ~= 1
        error('patworks:modelSelection:InvalidSplitSettings', ...
            'Ordered and predefined partitions require NumRepeats=1.');
    end
end

function validateNonTimeOptions(method, groups, labels, options)
    if ~isempty(options.InitialTrainSize) || ~isempty(options.TestSize) || options.Gap ~= 0
        error('patworks:modelSelection:InvalidSplitSettings', ...
            'InitialTrainSize, TestSize and Gap apply only to time splits.');
    end
    if method == "group" && isempty(groups)
        error('patworks:modelSelection:InvalidSplitSettings', ...
            'Group splitting requires Groups.');
    end
    if method == "stratified" && isempty(labels)
        error('patworks:modelSelection:InvalidSplitSettings', ...
            'Stratified splitting requires Labels.');
    end
    if ~isempty(labels) && ~any(method == ["stratified", "holdout", "random", "contiguous", "venetian"])
        error('patworks:modelSelection:InvalidSplitSettings', ...
            'Use Labels with stratified, random, holdout, contiguous or venetian splitting.');
    end
end

function splits = deterministicSplits(method, units, unitCount, count, folds, options)
    if method == "loo"
        assignment = (1:unitCount).';
    else
        predefined = patworks.modelSelection.internal.splitLabelCodes(options.FoldIDs, count, 'FoldIDs');
        if isempty(predefined)
            error('patworks:modelSelection:InvalidSplitSettings', ...
                'Predefined splits require FoldIDs.');
        end
        assignment = labelsForUnits(predefined, units, unitCount);
    end
    foldCount = max(assignment);
    if foldCount < 2 || (~isempty(options.NumFolds) && folds ~= foldCount)
        error('patworks:modelSelection:InvalidSplitSettings', ...
            'The implied number of folds must be at least two and match any explicit NumFolds.');
    end
    splits = partitionSplits(assignment(units), foldCount);
end

function splits = partitionSplits(rowFolds, folds)
    splits = repmat(emptySplit(), 1, folds);
    for fold = 1:folds
        splits(fold) = rowSplit(rowFolds == fold);
    end
end

function assignments = orderedAssignments(n, labels, folds, method, width)
    if isempty(labels)
        labels = ones(n, 1);
    end
    assignments = zeros(n, 1);
    for c = 1:max(labels)
        members = find(labels == c);
        m = numel(members);
        if method == "contiguous"
            sizes = floor(m / folds) + ((1:folds) <= mod(m, folds));
            assignments(members) = repelem(1:folds, sizes);
        else
            if ceil(m / double(width)) < folds
                error('patworks:modelSelection:InvalidSplitSettings', ...
                    'Each stratum needs at least one blind block per fold. Reduce BlockSize or NumFolds.');
            end
            assignments(members) = 1 + mod(floor((0:m - 1) / double(width)), folds);
        end
    end
end

function locks = lockedFolds(ids, units, folds)
    locks = [];
    if isempty(ids)
        return
    end
    if ~isnumeric(ids) || ~isreal(ids) || ~isvector(ids) || numel(ids) ~= numel(units) || ...
            any(~isfinite(ids) | fix(ids) ~= ids | ids < 0 | ids > folds, 'all')
        error('patworks:modelSelection:InvalidSplitSettings', ...
            'Partial FoldIDs must contain one integer in 0:NumFolds per row.');
    end
    ids = double(ids(:));
    locks = accumarray(units, ids, [], @max);
    if any(ids > 0 & ids ~= locks(units))
        error('patworks:modelSelection:ConflictingFolds', ...
            'Rows in one group cannot be locked to different folds.');
    end
end

function assignment = applyLocks(assignment, locks, labels, folds)
    assignment(locks > 0) = locks(locks > 0);
    if isempty(labels)
        labels = ones(size(assignment));
    end
    for c = 1:max(labels)
        members = labels == c;
        loads = accumarray(assignment(members), 1, [folds, 1]);
        % Repair only holes caused by locks by moving the last free unit from the largest fold
        for emptyFold = find(loads == 0).'
            free = find(members & locks == 0 & loads(assignment) > 1);
            if isempty(free)
                error('patworks:modelSelection:ConflictingFolds', ...
                    'Locked units prevent representation of every stratum in every fold.');
            end
            donorLoads = loads(assignment(free));
            unit = free(find(donorLoads == max(donorLoads), 1, 'last'));
            donor = assignment(unit);
            assignment(unit) = emptyFold;
            loads(donor) = loads(donor) - 1;
            loads(emptyFold) = 1;
        end
    end
end

function labels = labelsForUnits(rowLabels, units, unitCount)
    if isempty(rowLabels)
        labels = [];
        return
    end
    labels = accumarray(units, rowLabels, [unitCount, 1], @min);
    largest = accumarray(units, rowLabels, [unitCount, 1], @max);
    if any(labels ~= largest)
        error('patworks:modelSelection:InvalidSplitSettings', ...
            'All rows within a group must have the same class or predefined fold.');
    end
end

function assignments = foldAssignments(sizes, labels, folds, stream)
    if isempty(labels)
        labels = ones(size(sizes));
    end
    assignments = zeros(size(sizes));
    totalLoads = zeros(folds, 1);
    for class = 1:max(labels)
        units = find(labels == class);
        order = units(randperm(stream, numel(units)));
        [~, largestFirst] = sort(sizes(order), 'descend');
        order = order(largestFirst);
        priority = randperm(stream, folds);
        classLoads = zeros(folds, 1);
        for index = 1:numel(order)
            unit = order(index);
            candidates = find(classLoads == min(classLoads));
            candidates = candidates(totalLoads(candidates) == min(totalLoads(candidates)));
            choice = priority(find(ismember(priority, candidates), 1));
            assignments(unit) = choice;
            classLoads(choice) = classLoads(choice) + sizes(unit);
            totalLoads(choice) = totalLoads(choice) + sizes(unit);
        end
    end
end

function selected = holdoutUnits(labels, unitCount, fraction, stream)
    if unitCount < 2
        error('patworks:modelSelection:InvalidSplitSettings', ...
            'Holdout splitting requires at least two distinct samples or groups.');
    end
    if isempty(labels)
        labels = ones(unitCount, 1);
    end
    selected = cell(max(labels), 1);
    for class = 1:max(labels)
        members = find(labels == class);
        if numel(members) < 2
            error('patworks:modelSelection:InsufficientClasses', ...
                'Stratified holdout needs at least two samples or groups in every class.');
        end
        number = max(1, min(numel(members) - 1, round(double(fraction) * numel(members))));
        order = randperm(stream, numel(members));
        selected{class} = members(order(1:number));
    end
    selected = vertcat(selected{:});
end

function splits = timeSplits(count, folds, options, groups, labels)
    byGroup = strcmp(options.Method, 'group-time');
    if options.NumRepeats ~= 1 || ~isempty(labels) || (~byGroup && ~isempty(groups))
        error('patworks:modelSelection:InvalidSplitSettings', ...
            'Time designs require NumRepeats=1 and no Labels. For whole batches use Method="group-time".');
    end
    if byGroup
        if isempty(groups) || any(diff(groups) < 0)
            error('patworks:modelSelection:InvalidGroupTimeOrder', ...
                'Supply one chronological run of rows per batch in Groups.');
        end
        boundaries = [1; find(diff(groups) ~= 0) + 1; count + 1];
        count = numel(boundaries) - 1;
    end
    initial = options.InitialTrainSize;
    gap = double(options.Gap);
    if isempty(initial)
        initial = floor(count / (folds + 1));
    end
    block = options.TestSize;
    if isempty(block)
        block = floor((count - double(initial) - gap) / folds);
    end
    if ~isscalar(initial) || ~isscalar(block) || initial < 1 || block < 1 || ...
            fix(initial) ~= initial || fix(block) ~= block || ...
            double(initial) + gap + folds * double(block) > count
        error('patworks:modelSelection:InvalidSplitSettings', ...
            'Time windows require positive integer sizes fitting within the available rows or batches.');
    end
    initial = double(initial);
    block = double(block);
    splits = repmat(emptySplit(), 1, folds);
    for fold = 1:folds
        first = initial + gap + (fold - 1) * block + 1;
        if byGroup
            splits(fold).TrainIndices = (1:boundaries(first - gap) - 1).';
            splits(fold).GapIndices = (boundaries(first - gap):boundaries(first) - 1).';
            splits(fold).TestIndices = (boundaries(first):boundaries(first + block) - 1).';
        else
            splits(fold).TrainIndices = (1:first - gap - 1).';
            splits(fold).TestIndices = (first:first + block - 1).';
        end
    end
end

function value = rowSplit(testRows)
    value = struct('TrainIndices', find(~testRows), 'TestIndices', find(testRows));
end

function value = emptySplit()
    value = struct('TrainIndices', zeros(0, 1), 'TestIndices', zeros(0, 1));
end
