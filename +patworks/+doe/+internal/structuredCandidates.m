function groups = structuredCandidates(schema, candidates, fixed, hard, isFeasible)
    %structuredCandidates - Group the candidates of a plan by hard-to-change setting
    %   GROUPS = structuredCandidates(SCHEMA, CANDIDATES, FIXED, HARD,
    %   ISFEASIBLE) prepares the candidate runs of an optimal design for
    %   exchangeStructured, which gives every whole plot one setting of the
    %   factors named in HARD (none for a plan with blocks only).
    %
    %   Inputs:
    %       CANDIDATES - struct with Runs (table of different feasible
    %                    settings), Index (their numbers), Matrix (their model
    %                    rows), FixedMatrix (model rows of the decided runs) and
    %                    ModelInfo (second output of modelMatrix)
    %       FIXED      - struct with Runs (table of the decided runs),
    %                    WholePlot (the whole plot 1..FIXED.NumPlots of each),
    %                    NumPlots, Open (one logical per whole plot: it has runs
    %                    to choose) and Names (text per decided run, for errors)
    %       ISFEASIBLE - function that maps a table of settings to one logical
    %                    value per row
    %
    %   Result:
    %       Runs, Index, Matrix - the candidates. A whole plot with decided and
    %                    open runs keeps the setting of the decided ones. When
    %                    no candidate has it, candidates with it follow at the
    %                    end, with Index 0: every candidate with the hard-to-
    %                    change factors replaced. In a mixture the other parts
    %                    are scaled so that the fractions still sum to one
    %       HardGroup  - number 1, 2, ... of the hard-to-change setting
    %       SoftSettings - coded easy-to-change settings; two labels of a
    %                    category are one unit apart
    %       EligibleGroups - settings that any whole plot may get (not those
    %                    added for decided runs)
    %       PinnedGroup - setting of each whole plot with decided and open
    %                    runs, 0 for the others
    %       RankTolerance - tolerance of modelRank for the candidates and the
    %                    decided runs
    %       NumHardTerms - independent functions of the hard-to-change factors
    %                    alone that the model contains, the constant included.
    %                    Fewer whole plots than this cannot estimate the model
    %
    %   Settings that differ by less than 1e-9 on the coded scale are one
    %   setting: the vertices of a mixture carry rounding errors.
    %
    %   Error: patworks:doe:WholePlots when no feasible candidate can share the
    %   setting of a decided run.
    %
    %   See also assignWholePlots, exchangeStructured, patworks.doe.design
    isHard = ismember(schema.Names, hard);
    coded = schema.encode(candidates.Runs); coded = coded{:, :};
    decided = schema.encode(fixed.Runs); decided = decided{:, :};
    numCandidates = size(coded, 1);
    number = settingNumbers([coded(:, isHard); decided(:, isHard)]);

    runs = candidates.Runs; index = candidates.Index; matrix = candidates.Matrix;
    hardGroup = number(1:numCandidates);
    settings = hardGroup;
    numEligible = max([0; hardGroup]);
    groupOf = zeros(max([0; number]), 1);         % of every setting; 0: no candidate has it
    groupOf(1:numEligible) = 1:numEligible;
    pinned = zeros(fixed.NumPlots, 1);
    for w = reshape(unique(fixed.WholePlot), 1, [])
        if ~fixed.Open(w), continue; end
        row = find(fixed.WholePlot == w, 1);
        setting = number(numCandidates + row);
        if groupOf(setting) == 0
            added = withSetting(schema, coded(1:numCandidates, :), isHard, ...
                decided(row, isHard), isFeasible);
            if isempty(added)
                error('patworks:doe:WholePlots', ...
                    ['No candidate setting shares the hard-to-change setting of %s. Add ' ...
                    'settings with it to Candidates, or give the run a whole plot of its own.'], ...
                    fixed.Names(row));
            end
            groupOf(setting) = max(groupOf) + 1;
            addedCodes = schema.encode(added);
            coded = [coded; addedCodes{:, :}]; %#ok<AGROW> once per setting of a decided run
            runs = [runs; added]; %#ok<AGROW>
            index = [index; zeros(height(added), 1)]; %#ok<AGROW>
            matrix = [matrix; patworks.doe.modelMatrix(schema, added, ...
                Terms=candidates.ModelInfo.Terms)]; %#ok<AGROW>
            hardGroup = [hardGroup; repmat(groupOf(setting), height(added), 1)]; %#ok<AGROW>
            settings = [settings; repmat(setting, height(added), 1)]; %#ok<AGROW>
        end
        pinned(w) = groupOf(setting);
    end
    stacked = [matrix; candidates.FixedMatrix];
    settings = [settings; number(numCandidates+1:end)];
    [~, tolerance] = patworks.doe.internal.modelRank(stacked, schema);
    numHardTerms = size(stacked, 2) - ...
        patworks.doe.internal.modelRank(withinSettings(stacked, settings), schema);
    groups = struct('Runs', runs, 'Index', index, 'Matrix', matrix, 'HardGroup', hardGroup, ...
        'SoftSettings', softSettings(schema, coded, isHard), ...
        'EligibleGroups', (1:numEligible).', 'PinnedGroup', pinned, ...
        'RankTolerance', tolerance, 'NumHardTerms', numHardTerms);
end

function number = settingNumbers(codes)
    % Number of the setting in every row, by first appearance.
    if isempty(codes)
        number = ones(size(codes, 1), 1);           % no rows, or no factors
        return
    end
    [~, ~, number] = uniquetol(codes, 1e-9, 'ByRows', true, 'DataScale', 1);
    [~, ~, number] = unique(number, 'stable');
end

function rows = withinSettings(rows, number)
    % Subtract from each row the average of the rows with its setting. What a
    % combination of columns keeps is its dependence on the other factors.
    if isempty(rows), return; end
    counts = accumarray(number, 1);
    totals = sparse(number, (1:numel(number)).', 1)*rows;
    means = totals./counts;
    rows = rows - means(number, :);
end

function soft = softSettings(schema, coded, isHard)
    soft = zeros(size(coded, 1), 0);
    for k = find(~isHard)
        if schema.Types(k) == "categorical"
            labels = 1:numel(schema.Levels{k});
            soft = [soft, double(coded(:, k) == labels)/sqrt(2)]; %#ok<AGROW> a few factors
        else
            soft = [soft, coded(:, k)]; %#ok<AGROW>
        end
    end
end

function runs = withSetting(schema, coded, isHard, setting, isFeasible)
    % The different feasible runs that the candidates become with SETTING in
    % the hard-to-change factors.
    coded(:, isHard) = repmat(setting, size(coded, 1), 1);
    keep = true(size(coded, 1), 1);
    for group = reshape(unique(schema.MixtureGroups(schema.Types == "mixture")), 1, [])
        members = schema.MixtureGroups == group;
        soft = members & ~isHard;
        if ~any(members & isHard) || ~any(soft), continue; end
        parts = sum(coded(:, soft), 2);
        rest = 1 - sum(coded(:, members & isHard), 2);
        scaled = parts > 0;
        coded(scaled, soft) = coded(scaled, soft).*(rest(scaled)./parts(scaled));
        lower = schema.Bounds(soft, 1).'; upper = schema.Bounds(soft, 2).';
        keep = keep & abs(sum(coded(:, members), 2) - 1) <= 1e-10 & ...
            all(coded(:, soft) >= lower - 1e-12 & coded(:, soft) <= upper + 1e-12, 2);
    end
    coded = coded(keep, :);
    [~, first] = unique(settingNumbers(coded));
    runs = schema.decode(array2table(coded(first, :), VariableNames=cellstr(schema.Names)));
    if ~isempty(runs), runs = runs(isFeasible(runs), :); end
end
