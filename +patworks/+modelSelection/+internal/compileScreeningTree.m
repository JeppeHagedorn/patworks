function plan = compileScreeningTree(planTable, metadata)
    %compileScreeningTree - Compile a screening plan into a shared prefix tree
    %   PLAN = compileScreeningTree(PLANTABLE, METADATA) reads a screeningPlan
    %   table (stage label columns and a Steps struct per row, whose field
    %   order is the order the steps are applied), pools the distinct options
    %   of every stage, and builds the prefix tree of active steps with work
    %   units rooted at row-stateless prefixes for parallel evaluation.

    [stageNames, stageCells, stageLabels, choiceMatrix, stageOrder] = ...
        poolPlanOptions(planTable, metadata);
    nStages = numel(stageNames);
    stageSizes = cellfun(@numel, stageCells);
    stageKinds = cell(1, nStages);
    stageStateless = cell(1, nStages);
    for s = 1:nStages
        m = numel(stageCells{s});
        knds = strings(1, m);
        stls = false(1, m);
        for j = 1:m
            [~, knds(j), stls(j)] = ...
                patworks.modelSelection.internal.describeScreeningStep(stageCells{s}{j}, metadata);
        end
        stageKinds{s} = knds;
        stageStateless{s} = stls;
    end
    totalCombinations = height(planTable);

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
        for s = stageOrder(p, :)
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
        'StageNames', stageNames, ...
        'StageLabels', {stageLabels}, ...
        'StageOrder', stageOrder, ...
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

function [names, stageCells, stageLabels, choiceMatrix, order] = poolPlanOptions(planTable, metadata)
    % Distinct options per stage (by label, checked to be the same step),
    % each row's option index per stage and its order of application.
    if ~istable(planTable) || ~ismember('Steps', planTable.Properties.VariableNames) || ...
            ~iscell(planTable.Steps)
        error('patworks:modelSelection:InvalidPlan', ...
            'Supply stages or a plan made by screeningPlan (a table with a Steps column).');
    end
    nPipes = height(planTable);
    if nPipes == 0
        error('patworks:modelSelection:EmptyPlan', 'The plan has no pipelines.');
    end
    steps = planTable.Steps;
    first = steps{1};
    if ~isstruct(first) || ~isscalar(first) || isempty(fieldnames(first))
        error('patworks:modelSelection:InvalidPlan', ...
            'Each Steps entry must be a struct with one field per stage.');
    end
    names = string(fieldnames(first)).';
    nStages = numel(names);
    patworks.modelSelection.internal.checkStageNames(names);

    order = repmat(1:nStages, nPipes, 1);
    for p = 2:nPipes
        row = steps{p};
        if ~isstruct(row) || ~isscalar(row)
            error('patworks:modelSelection:InvalidPlan', ...
                'Steps entry %d is not a struct with one field per stage.', p);
        end
        fields = string(fieldnames(row)).';
        if isequal(fields, names)
            continue
        end
        [found, where] = ismember(fields, names);
        if numel(fields) ~= nStages || ~all(found)
            error('patworks:modelSelection:PlanStages', ...
                'Row %d of the plan has stages %s; row 1 has %s.', p, ...
                strjoin(fields, ", "), strjoin(names, ", "));
        end
        order(p, :) = where;
    end

    vars = string(planTable.Properties.VariableNames);
    stageCells = cell(1, nStages);
    stageLabels = cell(1, nStages);
    choiceMatrix = zeros(nPipes, nStages);
    for s = 1:nStages
        field = char(names(s));
        options = cell(nPipes, 1);
        for p = 1:nPipes
            options{p} = steps{p}.(field);
        end
        if any(vars == names(s))
            rowLabels = string(planTable.(field));
            if any(ismissing(rowLabels))
                error('patworks:modelSelection:InvalidPlan', ...
                    'Column %s of the plan has missing labels.', field);
            end
            [labels, firstRow, code] = unique(rowLabels, 'stable');
            if iscategorical(planTable.(field))
                % Keep the order the options were given in (the categories).
                [~, position] = ismember(labels, string(categories(planTable.(field))));
                [~, perm] = sort(position);
                labels = labels(perm);
                firstRow = firstRow(perm);
                renumber = zeros(numel(perm), 1);
                renumber(perm) = 1:numel(perm);
                code = renumber(code);
            end
            pool = options(firstRow).';
            for p = 1:nPipes
                if p ~= firstRow(code(p)) && ~isequaln(options{p}, pool{code(p)})
                    error('patworks:modelSelection:AmbiguousPlanLabel', ...
                        ['Stage %s uses the label "%s" for two different steps (rows %d ' ...
                         'and %d). Give them distinct Labels in screeningPlan.'], ...
                        field, labels(code(p)), firstRow(code(p)), p);
                end
            end
        else
            % A hand-made plan without label columns: pool equal steps and
            % label them from their settings.
            pool = cell(1, 0);
            code = zeros(nPipes, 1);
            for p = 1:nPipes
                match = 0;
                for j = 1:numel(pool)
                    if isequaln(pool{j}, options{p})
                        match = j;
                        break
                    end
                end
                if match == 0
                    pool{end + 1} = options{p}; %#ok<AGROW>
                    match = numel(pool);
                end
                code(p) = match;
            end
            labels = strings(1, numel(pool));
            for j = 1:numel(pool)
                labels(j) = patworks.modelSelection.internal.describeScreeningStep(pool{j}, metadata);
            end
            labels = uniqueLabels(labels);
        end
        for j = 1:numel(pool)
            patworks.modelSelection.internal.checkScreeningStep(pool{j});
        end
        stageCells{s} = reshape(pool, 1, []);
        stageLabels{s} = reshape(labels, 1, []);
        choiceMatrix(:, s) = code;
    end
end

function labels = uniqueLabels(labels)
    for j = 2:numel(labels)
        if any(labels(1:j - 1) == labels(j))
            base = labels(j);
            index = 2;
            while any(labels(1:j - 1) == base + " #" + index)
                index = index + 1;
            end
            labels(j) = base + " #" + index;
        end
    end
end
