function plan = compileScreeningTree(stages, mode, maxPipelines, seed, metadata)
    %compileScreeningTree - Expand arbitrary stage options into a shared prefix tree
    %   PLAN = compileScreeningTree(STAGES, MODE, MAXPIPELINES, SEED, METADATA)
    %   normalizes stage lists, optionally samples unique pipeline paths
    %   deterministically without materializing exponential grids in "random"
    %   mode, and compiles shared prefix subtrees rooted at row-stateless
    %   prefixes for high-throughput parallel evaluation.

    if ~iscell(stages) || isempty(stages)
        error('patworks:modelSelection:InvalidStages', ...
            'Supply stages as a nonempty cell array of stage options.');
    end

    nStages = numel(stages);
    stageCells = cell(1, nStages);
    stageSizes = zeros(1, nStages);
    stageLabels = cell(1, nStages);
    stageKinds = cell(1, nStages);
    stageStateless = cell(1, nStages);

    for s = 1:nStages
        opts = normalizeStageOptions(stages{s});
        if isempty(opts)
            error('patworks:modelSelection:EmptyStage', ...
                'Stage %d contains zero valid step candidates.', s);
        end
        m = numel(opts);
        lbls = strings(1, m);
        knds = strings(1, m);
        stls = false(1, m);
        for j = 1:m
            [lbls(j), knds(j), stls(j)] = ...
                patworks.modelSelection.internal.describeScreeningStep(opts{j}, metadata);
            if ~isempty(opts{j})
                opts{j} = forceSerialInnerStep(opts{j});
            end
        end
        stageCells{s} = opts;
        stageSizes(s) = m;
        stageLabels{s} = lbls;
        stageKinds{s} = knds;
        stageStateless{s} = stls;
    end

    totalCombinations = prod(double(stageSizes));
    if mode == "grid"
        if ~isempty(maxPipelines) && totalCombinations > maxPipelines
            error('patworks:modelSelection:MaxPipelinesExceeded', ...
                ['Stage grid defines %.0f pipelines, exceeding MaxPipelines (%d). ' ...
                 'Use Mode="random" or narrow stage grids.'], ...
                totalCombinations, maxPipelines);
        end
        choiceMatrix = fullCartesianIndices(stageSizes);
    else
        kSample = min(double(maxPipelines), totalCombinations);
        if kSample >= totalCombinations && totalCombinations <= 250000
            stream = RandStream('mrg32k3a', 'Seed', double(seed));
            allChoices = fullCartesianIndices(stageSizes);
            perm = randperm(stream, size(allChoices, 1), kSample);
            choiceMatrix = allChoices(sort(perm), :);
        else
            choiceMatrix = sampleUniqueCartesianRows(stageSizes, kSample, seed);
        end
    end

    nPipes = size(choiceMatrix, 1);
    % Build prefix trie over non-None active steps!
    % Two paths with different None placements that collapse to the exact
    % same sequence of active Transformer choices are deduplicated or share
    % identical trie nodes!
    maxNodes = nPipes * nStages + 1;
    parentNode = zeros(maxNodes, 1);
    nodeStage = zeros(maxNodes, 1);
    nodeChoice = zeros(maxNodes, 1);
    nodeLabel = strings(maxNodes, 1);
    nodeKind = strings(maxNodes, 1);
    nodePrefixStateless = true(maxNodes, 1);
    childrenMap = cell(maxNodes, 1);
    nNodes = 1; % Node 1 is the root (raw input X)
    nodeLabel(1) = "Raw";
    nodeKind(1) = "root";

    pipeLeafNode = zeros(nPipes, 1);
    pipeRecipe = strings(nPipes, 1);
    pipeFamily = strings(nPipes, 1);
    pipeVarSel = strings(nPipes, 1);

    for p = 1:nPipes
        curr = 1;
        tokens = strings(1, 0);
        prepTokens = strings(1, 0);
        selTokens = strings(1, 0);
        for s = 1:nStages
            cIdx = choiceMatrix(p, s);
            kind = stageKinds{s}(cIdx);
            if kind == "none"
                continue
            end
            lbl = stageLabels{s}(cIdx);
            tokens(end + 1) = lbl; %#ok<AGROW>
            if kind == "selection"
                selTokens(end + 1) = lbl; %#ok<AGROW>
            else
                prepTokens(end + 1) = lbl; %#ok<AGROW>
            end

            % Lookup or create child for (stage s, choice cIdx)
            existingChildren = childrenMap{curr};
            nextNode = 0;
            if ~isempty(existingChildren)
                match = existingChildren(:, 1) == s & existingChildren(:, 2) == cIdx;
                if any(match)
                    nextNode = existingChildren(find(match, 1), 3);
                end
            end
            if nextNode == 0
                nNodes = nNodes + 1;
                nextNode = nNodes;
                parentNode(nextNode) = curr;
                nodeStage(nextNode) = s;
                nodeChoice(nextNode) = cIdx;
                nodeLabel(nextNode) = lbl;
                nodeKind(nextNode) = kind;
                nodePrefixStateless(nextNode) = nodePrefixStateless(curr) && stageStateless{s}(cIdx);
                childrenMap{curr} = [existingChildren; s, cIdx, nextNode];
            end
            curr = nextNode;
        end

        pipeLeafNode(p) = curr;
        if isempty(tokens)
            pipeRecipe(p) = "Raw";
        else
            pipeRecipe(p) = strjoin(tokens, " -> ");
        end
        if isempty(prepTokens)
            pipeFamily(p) = "Raw";
        else
            % Family groups by primary preprocessing operation names (without numeric params)
            famParts = regexprep(prepTokens, '\(.*\)|\[.*\]', '');
            pipeFamily(p) = strjoin(famParts, "+");
        end
        if isempty(selTokens)
            pipeVarSel(p) = "FullSpectrum";
        else
            selParts = regexprep(selTokens, '\(.*\)|\[.*\]', '');
            pipeVarSel(p) = strjoin(selParts, "+");
        end
    end

    % Trim trie arrays
    parentNode = parentNode(1:nNodes);
    nodeStage = nodeStage(1:nNodes);
    nodeChoice = nodeChoice(1:nNodes);
    nodeLabel = nodeLabel(1:nNodes);
    nodeKind = nodeKind(1:nNodes);
    nodePrefixStateless = nodePrefixStateless(1:nNodes);
    childrenList = cell(nNodes, 1);
    for u = 1:nNodes
        if ~isempty(childrenMap{u})
            childrenList{u} = childrenMap{u}(:, 3).';
        else
            childrenList{u} = zeros(1, 0);
        end
    end

    % Partition trie into independent parallel work units!
    % A work unit is anchored at a maximal row-stateless node `u` (where `u`
    % is row-stateless and either `u` is a pipeline leaf or `u` has
    % sample-dependent children). Wait: to share hoisted row-stateless parent
    % transforms too, if `u` is a depth-1 row-stateless child of root (e.g.
    % 30 different SavGol windows), making each depth-1 subtree (plus root's
    % direct sample-dependent children) a work unit gives great task counts
    % AND zero redundant computation of depth-1 steps!
    workRoots = buildWorkUnits(nNodes, childrenList, nodePrefixStateless, pipeLeafNode);

    plan = struct( ...
        'StageCells', {stageCells}, ...
        'StageSizes', stageSizes, ...
        'TotalCombinations', totalCombinations, ...
        'ChoiceMatrix', choiceMatrix, ...
        'NumPipelines', nPipes, ...
        'PipeLeafNode', pipeLeafNode, ...
        'PipeRecipe', pipeRecipe, ...
        'PipeFamily', pipeFamily, ...
        'PipeVarSel', pipeVarSel, ...
        'NumNodes', nNodes, ...
        'ParentNode', parentNode, ...
        'NodeStage', nodeStage, ...
        'NodeChoice', nodeChoice, ...
        'NodeLabel', nodeLabel, ...
        'NodeKind', nodeKind, ...
        'NodePrefixStateless', nodePrefixStateless, ...
        'Children', {childrenList}, ...
        'WorkUnits', {workRoots});
end

function units = buildWorkUnits(nNodes, childrenList, nodePrefixStateless, pipeLeafNode)
    % Decompose the trie into disjoint subtrees at the frontier of
    % row-stateless prefixes so every hoisted prefix is evaluated ONCE and
    % parallel tasks are balanced!
    isLeafTarget = false(nNodes, 1);
    isLeafTarget(pipeLeafNode) = true;

    % Frontier nodes: row-stateless nodes `u` that either have a
    % pipeline terminating at `u` OR have at least one non-stateless child!
    % Wait: if `u` is stateless and has stateless child `v`, computing `u`
    % once and branching to `v1, v2` inside one unit avoids recomputing `u`!
    % What if root (1) has 40 stateless children `c1..c40` (e.g. 40 SavGol
    % settings), and each `ci` has `{None, SNV}` (stateless) -> `{MC, Auto}`?
    % Root (1) requires ZERO computation (`X` is already in memory)!
    % And `c1..c40` are independent subtrees! Even better: if `c1` is cheap
    % (`SavGol`), splitting at depth 2 when depth-1 count < 20 gives plenty
    % of parallel tasks while only recomputing fast `SavGol` at most 2x, OR
    % splitting at all depth-1 children of root + direct sample-dependent
    % children of root!
    rootChildren = childrenList{1};
    units = {};

    % Pipelines terminating directly at root ("Raw")
    if isLeafTarget(1)
        units{end + 1} = struct('AnchorNode', 1, 'DirectRootOnly', true);
    end

    statelessChildren = rootChildren(nodePrefixStateless(rootChildren));
    dependentChildren = rootChildren(~nodePrefixStateless(rootChildren));

    % Each sample-dependent child of root (e.g. MSC, MeanCenter, VIP when Stage 1 = None)
    % is its own independent subtree task!
    for c = dependentChildren
        units{end + 1} = struct('AnchorNode', c, 'DirectRootOnly', false); %#ok<AGROW>
    end

    % If there are few depth-1 stateless children (< 16) and they have multiple
    % stateless grandchildren, expand one more level for finer 20-worker concurrency
    if numel(statelessChildren) > 0 && numel(statelessChildren) < 16
        for c = statelessChildren
            gc = childrenList{c};
            statelessGC = gc(nodePrefixStateless(gc));
            dependentGC = gc(~nodePrefixStateless(gc));
            if numel(statelessGC) >= 2
                if isLeafTarget(c) || ~isempty(dependentGC)
                    units{end + 1} = struct('AnchorNode', c, 'ExcludeNodes', statelessGC, 'DirectRootOnly', false); %#ok<AGROW>
                end
                for g = statelessGC
                    units{end + 1} = struct('AnchorNode', g, 'DirectRootOnly', false); %#ok<AGROW>
                end
            else
                units{end + 1} = struct('AnchorNode', c, 'DirectRootOnly', false); %#ok<AGROW>
            end
        end
    else
        for c = statelessChildren
            units{end + 1} = struct('AnchorNode', c, 'DirectRootOnly', false); %#ok<AGROW>
        end
    end
    units = reshape(units, [], 1);
end

function opts = normalizeStageOptions(stage)
    if isempty(stage)
        opts = {[]};
        return
    end
    if ~iscell(stage)
        opts = {stage};
    else
        % Flatten one nested cell level if user wrote {[], stepGrid(...)}
        opts = cell(1, 0);
        for k = 1:numel(stage)
            item = stage{k};
            if iscell(item)
                opts = [opts, reshape(item, 1, [])]; %#ok<AGROW>
            else
                opts{end + 1} = item; %#ok<AGROW>
            end
        end
    end
    for k = 1:numel(opts)
        item = opts{k};
        if isempty(item) || ((isstring(item) || ischar(item)) && strcmpi(string(item), "none"))
            opts{k} = [];
        elseif ~isobject(item) || ~isscalar(item) || ~isprop(item, 'IsFitted')
            error('patworks:modelSelection:InvalidScreeningStep', ...
                'Stage entries must be unfitted PATworks Transformers, [], or stepGrid cells.');
        elseif item.IsFitted
            error('patworks:modelSelection:FittedTemplate', ...
                'Every screening stage step must be unfitted.');
        end
    end
end

function step = forceSerialInnerStep(step)
    % Ensure inner row-parallel transformers (AsLS, AirPLS, VSN, MedianFilter)
    % retain NJobs="auto" or NJobs=1 safely without nested pool errors; note
    % parallelPlan already forces serial inside workers automatically!
end

function mat = fullCartesianIndices(sizes)
    k = numel(sizes);
    ranges = arrayfun(@(s) 1:s, sizes, UniformOutput=false);
    grids = cell(1, k);
    [grids{:}] = ndgrid(ranges{:});
    mat = zeros(numel(grids{1}), k);
    for col = 1:k
        mat(:, col) = grids{col}(:);
    end
end

function mat = sampleUniqueCartesianRows(sizes, kSample, seed)
    stream = RandStream('mrg32k3a', 'Seed', double(seed));
    nStages = numel(sizes);
    mat = zeros(kSample, nStages);
    seen = containers.Map('KeyType', 'char', 'ValueType', 'logical');
    filled = 0;
    attempts = 0;
    maxAttempts = max(1000, 20 * kSample);
    while filled < kSample && attempts < maxAttempts
        attempts = attempts + 1;
        row = zeros(1, nStages);
        for s = 1:nStages
            row(s) = randi(stream, sizes(s));
        end
        key = sprintf('%d,', row);
        if ~isKey(seen, key)
            seen(key) = true;
            filled = filled + 1;
            mat(filled, :) = row;
        end
    end
    mat = sortrows(mat(1:filled, :));
end
