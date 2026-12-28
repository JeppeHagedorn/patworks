function space = searchFactors(schema, constraint, hold, onlyLevels)
    %searchFactors - The factors as a search for the next run sees them
    %   SPACE = searchFactors(SCHEMA, CONSTRAINT, HOLD, ONLYLEVELS) describes
    %   where a search may look. HOLD is a one-row table or a scalar struct with
    %   the factors that stay at one value ([] for none). ONLYLEVELS is true, or
    %   the names of numeric factors, when only their declared Levels can be set
    %   (false or no names: every value between the bounds). Such a factor becomes
    %   a category for the search, with its levels, or its one value, as labels.
    %   directSearch and roundSetting then need no change; the model still gets
    %   the numbers. CONSTRAINT is a handle as for regionPoints, or [].
    %
    %   SPACE is a scalar struct. "Codes" are settings in the coding of
    %   SPACE.Schema, "coded" settings are in that of SCHEMA (FactorSchema.encode):
    %       Schema     - FactorSchema of the search
    %       Constraint - the condition for tables of SPACE.Schema, or []
    %       Factors    - SCHEMA
    %       Condition  - CONSTRAINT
    %       IsFree     - 1-by-factors: false for a factor that became a category
    %       Coded      - 1-by-factors cell: coded values of its labels, [] if free
    %       Physical   - the same in physical units, or as text labels
    %       Grid, Sample - codes that cover the region, from regionPoints, each
    %                    listed once; with labels only, all their combinations.
    %                    Sample may have no rows when the condition leaves very
    %                    little. Its first rows alone cover the region too: a
    %                    grid of more than 2000 rows is listed in random order,
    %                    the same on every call
    %       IsUniform  - is Sample spread evenly over the region? See regionPoints
    %       toCoded    - handle: codes to coded settings
    %       toCodes    - handle: [CODES, INSIDE] = toCodes(CODED). INSIDE is false
    %                    for a setting that the search cannot reach: outside the
    %                    bounds, or with another value of a restricted factor.
    %                    Its row of CODES is then not to be used. The condition
    %                    is not checked
    %       toRuns     - handle: a table of SPACE.Schema to one of SCHEMA
    %
    %   With HOLD or ONLYLEVELS false or empty, SPACE.Schema is SCHEMA.
    %
    %   Errors: patworks:doe:SearchFactors when HOLD or ONLYLEVELS names no
    %   factor, a part of a mixture, or a value that the factor cannot have.
    %   patworks:doe:NoFeasibleRuns when no setting tried is allowed.
    %
    %   See also searchRuns, startRuns, bestByChance, regionPoints
    numFactors = numel(schema.Names);
    [coded, physical] = deal(cell(1, numFactors));
    for k = levelFactors(schema, onlyLevels)
        physical{k} = schema.Levels{k};
    end
    [heldNames, held] = heldValues(hold);
    for j = 1:numel(heldNames)
        k = factorNumber(schema, heldNames(j), "Hold");
        physical{k} = heldValue(schema, k, held{j});
    end
    isFree = cellfun(@isempty, physical);

    search = schema;
    if ~all(isFree)
        types = schema.Types;
        bounds = schema.Bounds;
        levels = schema.Levels;
        for k = find(~isFree)
            coded{k} = physical{k};
            if schema.Types(k) == "categorical"
                [~, coded{k}] = ismember(physical{k}, schema.Levels{k});
            else
                coded{k} = 2*(physical{k} - bounds(k, 1))/diff(bounds(k, :)) - 1;
            end
            types(k) = "categorical";
            bounds(k, :) = NaN;
            levels{k} = string(1:numel(physical{k}));
        end
        search = patworks.doe.FactorSchema(schema.Names, Types=types, Bounds=bounds, ...
            Levels=levels, Units=schema.Units, MixtureGroups=schema.MixtureGroups);
    end
    toRuns = @(runs) physicalRuns(runs, schema, physical);
    condition = [];
    if ~isempty(constraint)
        condition = constraint;
        if ~all(isFree), condition = @(runs) constraint(toRuns(runs)); end
    end
    region = coveringPoints(search, condition);
    if isempty(region.Grid) && isempty(region.Sample)
        error('patworks:doe:NoFeasibleRuns', ...
            'None of the settings tried is allowed; loosen the constraint or widen the bounds.');
    end
    space = struct('Schema', search, 'Constraint', condition, 'Factors', schema, ...
        'Condition', constraint, 'IsFree', isFree, 'Coded', {coded}, 'Physical', {physical}, ...
        'Grid', unique(region.Grid, 'rows', 'stable'), ...
        'Sample', unique(region.Sample, 'rows', 'stable'), ...
        'IsUniform', region.IsUniform, ...
        'toCoded', @(codes) codedSettings(codes, coded), ...
        'toCodes', @(values) searchCodes(values, schema, coded), 'toRuns', toRuns);
end

function region = coveringPoints(search, condition)
    % As regionPoints. With labels only, their combinations are the region.
    [region, isDrawn] = gridOrSample(search, condition);
    number = size(region.Sample, 1);
    if ~isDrawn && number > 2000
        % gapRun and startRuns take the first 2000 rows. In the order of a grid
        % these would lack the last levels of the last factor.
        stream = RandStream('mrg32k3a', 'Seed', 1400);
        region.Sample = region.Sample(randperm(stream, number), :);
    end
end

function [region, isDrawn] = gridOrSample(search, condition)
    % ISDRAWN: Sample consists of random settings, not of a grid.
    isDrawn = false;
    if all(search.Types == "categorical")
        [runs, ~, status] = patworks.doe.internal.candidateGrid(search, 3, true, 20000);
        if status == "ok"
            runs = runs(patworks.doe.internal.feasibleRuns(condition, runs), :);
            codes = table2array(search.encode(runs));
            region = struct('Grid', codes, 'Sample', codes, 'IsUniform', true);
            return
        end
    end
    region = patworks.doe.internal.regionPoints(search, condition);
    isDrawn = region.IsUniform;
end

function factors = levelFactors(schema, onlyLevels)
    % Row of the numeric factors that stay on their Levels.
    if islogical(onlyLevels) && isscalar(onlyLevels)
        factors = zeros(1, 0);
        if onlyLevels
            factors = find(schema.Types == "continuous" & ~cellfun(@isempty, schema.Levels));
            if isempty(factors)
                error('patworks:doe:SearchFactors', ...
                    'OnlyLevels needs a continuous factor with declared Levels.');
            end
        end
        return
    end
    if ~(ischar(onlyLevels) || isstring(onlyLevels) || iscellstr(onlyLevels))
        error('patworks:doe:SearchFactors', 'OnlyLevels must be true, false or factor names.');
    end
    names = reshape(string(onlyLevels), 1, []);
    factors = zeros(1, numel(names));
    for j = 1:numel(names)
        factors(j) = factorNumber(schema, names(j), "OnlyLevels");
        if schema.Types(factors(j)) == "continuous" && isempty(schema.Levels{factors(j)})
            error('patworks:doe:SearchFactors', ...
                'OnlyLevels names %s, but this factor has no declared Levels.', names(j));
        end
    end
    factors = factors(schema.Types(factors) == "continuous");    % a category has only labels
end

function [names, values] = heldValues(hold)
    % Names (row) and values (cell) of the factors that are held.
    names = strings(1, 0);
    values = cell(1, 0);
    if isequal(hold, []), return; end
    if istable(hold) && height(hold) == 1
        names = string(hold.Properties.VariableNames);
        values = cell(1, numel(names));
        for j = 1:numel(names), values{j} = hold.(names(j)); end
    elseif isstruct(hold) && isscalar(hold)
        names = reshape(string(fieldnames(hold)), 1, []);
        values = struct2cell(hold);
    else
        error('patworks:doe:SearchFactors', 'Hold must be a table with one row or a scalar struct.');
    end
end

function value = heldValue(schema, k, value)
    % The value as a double or as the declared text label.
    name = schema.Names(k);
    if schema.Types(k) == "categorical"
        isText = ischar(value) || isstring(value) || iscellstr(value) || iscategorical(value);
        if isText, value = string(value); end
        if ~isText || ~isscalar(value) || ~ismember(value, schema.Levels{k})
            error('patworks:doe:SearchFactors', 'Hold needs one declared label of %s: %s.', ...
                name, strjoin(schema.Levels{k}, ", "));
        end
        return
    end
    low = schema.Bounds(k, 1);
    high = schema.Bounds(k, 2);
    if ~isnumeric(value) || ~isreal(value) || ~isscalar(value) || ...
            ~(value >= low && value <= high)
        error('patworks:doe:SearchFactors', 'Hold needs one number from %g to %g for %s.', ...
            low, high, name);
    end
    value = double(value);
end

function k = factorNumber(schema, name, option)
    k = find(schema.Names == name);
    if ~isscalar(k)
        error('patworks:doe:SearchFactors', '%s names %s, which is not a factor.', option, name);
    end
    if schema.Types(k) == "mixture"
        error('patworks:doe:SearchFactors', ...
            ['%s names %s, a part of a mixture. Its amount follows from the other parts; ' ...
            'use ConstraintFcn or other bounds instead.'], option, name);
    end
end

function values = codedSettings(codes, coded)
    values = codes;
    for k = find(~cellfun(@isempty, coded))
        values(:, k) = reshape(coded{k}(codes(:, k)), [], 1);
    end
end

function [codes, inside] = searchCodes(values, schema, coded)
    codes = values;
    inside = true(size(values, 1), 1);
    for k = 1:numel(coded)
        if ~isempty(coded{k})
            % The same setting: within a millionth of the range, or the same label.
            [distance, codes(:, k)] = min(abs(values(:, k) - reshape(coded{k}, 1, [])), [], 2);
            inside = inside & distance <= 2e-6;
        elseif schema.Types(k) == "continuous"
            inside = inside & abs(values(:, k)) <= 1 + 1e-9;
            codes(:, k) = min(max(values(:, k), -1), 1);
        elseif schema.Types(k) == "mixture"
            low = schema.Bounds(k, 1);
            high = schema.Bounds(k, 2);
            inside = inside & values(:, k) >= low - 1e-12 & values(:, k) <= high + 1e-12;
            codes(:, k) = min(max(values(:, k), low), high);
        end
    end
    isPart = schema.Types == "mixture";
    for group = reshape(unique(schema.MixtureGroups(isPart), 'stable'), 1, [])
        inside = inside & abs(sum(values(:, schema.MixtureGroups == group), 2) - 1) <= 1e-10;
    end
end

function runs = physicalRuns(runs, schema, physical)
    for k = find(~cellfun(@isempty, physical))
        name = schema.Names(k);
        number = str2double(runs.(name));        % the labels are "1", "2", ...
        runs.(name) = reshape(physical{k}(number), [], 1);
    end
end
