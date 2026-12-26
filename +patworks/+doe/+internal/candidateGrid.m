function [runs, count, status] = candidateGrid(schema, degree, threeLevels, limit)
    %candidateGrid - Grid of candidate settings for a factor schema
    %   [RUNS, COUNT, STATUS] = candidateGrid(SCHEMA, DEGREE, THREELEVELS,
    %   LIMIT) crosses the settings of all factors, first factor fastest: the
    %   declared Levels of a continuous factor, or without Levels its two
    %   bounds (three equally spaced values when THREELEVELS is true); every
    %   label of a categorical factor; for a mixture group the simplex lattice
    %   of DEGREE (fractions that are multiples of 1/DEGREE) inside the bounds.
    %
    %   RUNS is a table of physical settings. It has no rows unless STATUS is
    %   "ok". COUNT is the number of rows of the grid, known before the factors
    %   are crossed. STATUS is
    %       "ok"                - RUNS holds the grid
    %       "empty"             - no lattice point lies inside the mixture
    %                             bounds (COUNT is 0)
    %       "lattice-too-large" - one mixture lattice alone has more than LIMIT
    %                             points (COUNT is that number, before its
    %                             bounds are applied)
    %       "too-large"         - the crossed grid has more than LIMIT rows
    %
    %   A grid that cannot be used is reported and never raised, so that the
    %   caller decides whether it is an error.
    %
    %   References:
    %     Scheffe, H. (1958). Experiments with mixtures. J. R. Stat. Soc. B 20,
    %       344-360.
    %
    %   See also predictionRegion, patworks.doe.design
    p = numel(schema.Names);
    runs = physicalTable(schema, zeros(0, p));
    units = {}; columns = {}; handled = false(1, p);
    for k = 1:p
        if handled(k), continue; end
        if schema.Types(k) == "mixture"
            members = find(schema.MixtureGroups == schema.MixtureGroups(k));
            parts = numel(members);
            expected = exp(gammaln(degree + parts) - gammaln(degree + 1) - gammaln(parts));
            if expected > limit + 1e-6
                count = round(expected); status = "lattice-too-large";
                return
            end
            values = compositions(degree, parts)/degree;
            inside = all(values >= schema.Bounds(members, 1).' - 1e-12 & ...
                values <= schema.Bounds(members, 2).' + 1e-12, 2);
            values = values(inside, :);
        else
            members = k;
            if schema.Types(k) == "categorical"
                values = (1:numel(schema.Levels{k})).';
            else
                physical = schema.Levels{k};
                if isempty(physical)
                    physical = linspace(schema.Bounds(k, 1), schema.Bounds(k, 2), ...
                        2 + double(threeLevels));
                end
                values = 2*(physical(:) - schema.Bounds(k, 1))/diff(schema.Bounds(k, :)) - 1;
            end
        end
        handled(members) = true;
        units{end+1} = values; columns{end+1} = members; %#ok<AGROW>
    end
    count = prod(cellfun(@(values) size(values, 1), units));
    if count < 1
        status = "empty";
        return
    elseif count > limit
        status = "too-large";
        return
    end
    status = "ok";
    coded = zeros(1, p);
    for unit = 1:numel(units)
        values = units{unit}; previous = size(coded, 1);
        coded = repmat(coded, size(values, 1), 1);
        coded(:, columns{unit}) = repelem(values, previous, 1);
    end
    runs = physicalTable(schema, coded);
end

function runs = physicalTable(schema, coded)
    runs = schema.decode(array2table(coded, VariableNames=cellstr(schema.Names)));
end

function values = compositions(total, parts)
    % Rows of nonnegative integers that sum to total, first part slowest.
    if parts == 1, values = total; return; end
    blocks = cell(total + 1, 1);
    for first = 0:total
        rest = compositions(total - first, parts - 1);
        blocks{first+1} = [repmat(first, size(rest, 1), 1), rest];
    end
    values = vertcat(blocks{:});
end
