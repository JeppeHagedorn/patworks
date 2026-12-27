function [setting, coded, numTried] = roundSetting(schema, coded, step, objective, constraint)
    %roundSetting - Best round setting next to an exact one
    %   [SETTING, CODED, NUMTRIED] = roundSetting(SCHEMA, CODED, STEP,
    %   OBJECTIVE, CONSTRAINT) rounds the coded setting CODED (one row) to
    %   multiples of STEP, one physical step per factor (see roundingStep).
    %   Rounding every factor to its nearest multiple can push the setting over
    %   a limit. Therefore all combinations of the multiples next to it are
    %   scored by OBJECTIVE and the best one is returned.
    %
    %   OBJECTIVE maps coded settings to one score per row, as in directSearch:
    %   larger is better, and -Inf or NaN mark a setting that must not be
    %   used. CONSTRAINT maps a table of settings to one logical value per row
    %   ([] for none).
    %
    %   SETTING is a one-row table of physical settings that are multiples of
    %   STEP exactly as typed (56.6 and not 56.600000000000001), CODED the same
    %   setting in coded units and NUMTRIED the number of combinations. SETTING
    %   is [] when none of them may be used.
    %
    %   Which combinations: the multiple below and above for every factor; if
    %   none of these may be used, two on each side (up to seven factors). With
    %   more than ten factors to round only the nearest multiple inside the
    %   bounds. The largest part of a mixture takes what the others leave.
    %   Categories stay.
    %
    %   See also roundingStep, directSearch, patworks.doe.findBestSetting
    exact = physicalValues(schema, coded);
    [rounded, fillers] = roundedFactors(schema, exact);
    numRounded = numel(rounded);
    setting = [];
    numTried = 0;
    for reach = 1:2
        if reach == 2 && numRounded > 7, return; end
        choices = cell(1, numRounded);
        for j = 1:numRounded
            k = rounded(j);
            position = exact(k)/step(k);
            multiples = floor(position) + (1 - reach:reach).';
            if numRounded > 10
                % The nearest one between the bounds; an exact value on a bound
                % may be nearest to a multiple outside.
                multiples = min(max(round(position), ceil(schema.Bounds(k, 1)/step(k) - 1e-9)), ...
                    floor(schema.Bounds(k, 2)/step(k) + 1e-9));
            end
            values = round(multiples*step(k), 12, 'significant');
            slack = 1e-9*diff(schema.Bounds(k, :));
            inside = values >= schema.Bounds(k, 1) - slack & values <= schema.Bounds(k, 2) + slack;
            choices{j} = min(max(values(inside), schema.Bounds(k, 1)), schema.Bounds(k, 2));
        end
        trials = repmat(exact, prod(cellfun(@numel, choices)), 1);
        trials(:, rounded) = everyCombination(choices);
        possible = true(size(trials, 1), 1);
        for filler = fillers
            others = schema.MixtureGroups == schema.MixtureGroups(filler);
            others(filler) = false;
            trials(:, filler) = round(1 - sum(trials(:, others), 2), 12);
            possible = possible & trials(:, filler) >= schema.Bounds(filler, 1) & ...
                trials(:, filler) <= schema.Bounds(filler, 2);
        end
        trials = trials(possible, :);
        numTried = numTried + size(trials, 1);
        settings = settingTable(schema, trials);
        settings = settings(patworks.doe.internal.feasibleRuns(constraint, settings), :);
        if isempty(settings), continue; end
        codes = table2array(schema.encode(settings));
        score = objective(codes);
        score(isnan(score)) = -Inf;
        [best, row] = max(score);
        if best > -Inf
            setting = settings(row, :);
            coded = codes(row, :);
            return
        end
    end
end

function values = physicalValues(schema, coded)
    % Physical values as numbers; a category keeps the number of its label.
    values = coded;
    continuous = schema.Types == "continuous";
    low = schema.Bounds(continuous, 1).';
    high = schema.Bounds(continuous, 2).';
    values(continuous) = low + (coded(continuous) + 1).*(high - low)/2;
end

function [rounded, fillers] = roundedFactors(schema, exact)
    % FILLERS: the largest part of every mixture, which takes the remainder.
    mixture = schema.Types == "mixture";
    groups = reshape(unique(schema.MixtureGroups(mixture), 'stable'), 1, []);
    fillers = zeros(1, numel(groups));
    for g = 1:numel(groups)
        members = find(schema.MixtureGroups == groups(g));
        [~, largest] = max(exact(members));
        fillers(g) = members(largest);
    end
    rounded = setdiff(find(schema.Types ~= "categorical"), fillers);
end

function rows = everyCombination(choices)
    % Every combination of one value from each cell, the first changing fastest.
    rows = zeros(1, 0);
    for j = 1:numel(choices)
        values = choices{j};
        rows = [repmat(rows, numel(values), 1), repelem(values, size(rows, 1), 1)];
    end
end

function settings = settingTable(schema, values)
    % A table from physical values without the rounding of FactorSchema.decode.
    settings = table();
    for k = 1:numel(schema.Names)
        column = values(:, k);
        if schema.Types(k) == "categorical"
            labels = schema.Levels{k};
            column = reshape(labels(column), [], 1);
        end
        settings.(schema.Names(k)) = column;
    end
end
