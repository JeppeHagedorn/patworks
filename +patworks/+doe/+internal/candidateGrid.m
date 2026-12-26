function [runs, count, status, used] = candidateGrid(schema, degree, threeLevels, limit, points)
    %candidateGrid - Grid of candidate settings for a factor schema
    %   [RUNS, COUNT, STATUS, USED] = candidateGrid(SCHEMA, DEGREE,
    %   THREELEVELS, LIMIT, POINTS) crosses the settings of all factors, first
    %   factor fastest: the declared Levels of a continuous factor, or without
    %   Levels its two bounds (three equally spaced values when THREELEVELS is
    %   true); every label of a categorical factor; for a mixture group the
    %   settings that POINTS names:
    %       "lattice"          - (default) the simplex lattice of DEGREE
    %                            (fractions that are multiples of 1/DEGREE)
    %                            inside the bounds
    %       "simplex-centroid" - the centroids of all subsets of the vertices
    %                            of the simplex above the lower bounds, 2^m-1
    %                            settings of m parts. Every upper bound must
    %                            lie outside this simplex
    %       "vertices"         - the extreme vertices of the bounded region,
    %                            the centroids of its edges and
    %                            two-dimensional faces and the overall centroid
    %                            (see mixtureRegion)
    %       "auto"             - the lattice for a group whose parts are all
    %                            free in [0,1], the vertices and centroids for
    %                            the others. The face centroids, then the edge
    %                            centroids are left out when the grid would
    %                            exceed LIMIT; when the vertices alone exceed
    %                            it, every group uses the lattice
    %
    %   RUNS is a table of physical settings. It has no rows unless STATUS is
    %   "ok". COUNT is the number of rows of the grid, known before the factors
    %   are crossed. USED holds one text per mixture group, in the order of
    %   their first parts: "lattice", "simplex-centroid", "vertices",
    %   "vertices+edges" or "vertices+edges+faces". STATUS is
    %       "ok"                - RUNS holds the grid
    %       "empty"             - no lattice point lies inside the mixture
    %                             bounds (COUNT is 0)
    %       "lattice-too-large" - one mixture lattice alone has more than LIMIT
    %                             points (COUNT is that number, before its
    %                             bounds are applied)
    %       "too-large"         - the crossed grid has more than LIMIT rows, or
    %                             the points of one mixture group are more than
    %                             LIMIT or have more than 14 bounded parts to
    %                             list (COUNT is NaN when it is not known)
    %       "not-a-simplex"     - an upper bound cuts the simplex of
    %                             "simplex-centroid" (COUNT is 0)
    %
    %   A grid that cannot be used is reported and never raised, so that the
    %   caller decides whether it is an error.
    %
    %   References:
    %     Scheffe, H. (1958). Experiments with mixtures. J. R. Stat. Soc. B 20,
    %       344-360 (simplex lattice).
    %     Scheffe, H. (1963). The simplex-centroid design for experiments with
    %       mixtures. J. R. Stat. Soc. B 25, 235-263.
    %     McLean, R.A. and Anderson, V.L. (1966). Extreme vertices design of
    %       mixture experiments. Technometrics 8, 447-454.
    %
    %   See also mixtureRegion, predictionRegion, patworks.doe.design
    if nargin < 5, points = "lattice"; end
    points = string(points);
    runs = physicalTable(schema, zeros(0, numel(schema.Names)));
    [units, columns] = factorSettings(schema, threeLevels);
    mixtures = find(schema.Types(cellfun(@(members) members(1), columns)) == "mixture");
    numGroups = numel(mixtures);
    lower = cell(1, numGroups); upper = cell(1, numGroups); free = false(1, numGroups);
    for g = 1:numGroups
        bounds = schema.Bounds(columns{mixtures(g)}, :);
        lower{g} = bounds(:, 1).'; upper{g} = bounds(:, 2).';
        free(g) = all(lower{g} == 0) && all(upper{g} == 1);
    end
    used = repmat("lattice", 1, numGroups);
    if points == "auto"
        used(~free) = "vertices";
    else
        used(:) = points;
    end

    regions = cell(1, numGroups); dimensions = cell(1, numGroups);
    reached = repmat(2, 1, numGroups);
    for g = 1:numGroups
        switch used(g)
            case "lattice"
                [units{mixtures(g)}, count] = latticeInside(degree, lower{g}, upper{g}, limit);
                if count > limit, status = "lattice-too-large"; return; end
            case "simplex-centroid"
                [units{mixtures(g)}, count, status] = simplexCentroid(lower{g}, upper{g}, limit);
                if status ~= "ok", return; end
            otherwise
                [regions{g}, dimensions{g}, reached(g)] = ...
                    patworks.doe.internal.mixtureRegion(lower{g}, upper{g}, 2, limit);
        end
    end
    count = gridSize(units);

    bounded = used == "vertices";
    if any(bounded)
        names = ["vertices", "vertices+edges", "vertices+edges+faces"];
        lowest = 2; count = NaN; fits = false;
        if points == "auto", lowest = 0; end
        for level = 2:-1:lowest
            if any(reached(bounded) < level), continue; end
            for g = find(bounded)
                keep = dimensions{g} <= level;
                keep(end) = true;               % the overall centroid
                units{mixtures(g)} = regions{g}(keep, :);
            end
            used(bounded) = names(level + 1);
            count = gridSize(units); fits = count <= limit;
            if fits, break; end
        end
        if ~fits && points == "auto"
            used(bounded) = "lattice";
            for g = find(bounded)
                [units{mixtures(g)}, count] = latticeInside(degree, lower{g}, upper{g}, limit);
                if count > limit, status = "lattice-too-large"; return; end
            end
            count = gridSize(units);
        elseif ~fits
            status = "too-large";
            return
        end
    end
    if count < 1
        status = "empty";
        return
    elseif count > limit
        status = "too-large";
        return
    end
    status = "ok";
    coded = zeros(1, numel(schema.Names));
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

function count = gridSize(units)
    count = prod(cellfun(@(values) size(values, 1), units));
end

function [units, columns] = factorSettings(schema, threeLevels)
    % One entry per process factor or mixture group: its coded settings (left
    % empty for a mixture) and the schema columns they belong to.
    p = numel(schema.Names);
    units = {}; columns = {}; handled = false(1, p);
    for k = 1:p
        if handled(k), continue; end
        members = k; values = [];
        if schema.Types(k) == "mixture"
            members = find(schema.MixtureGroups == schema.MixtureGroups(k));
        elseif schema.Types(k) == "categorical"
            values = (1:numel(schema.Levels{k})).';
        else
            physical = schema.Levels{k};
            if isempty(physical)
                physical = linspace(schema.Bounds(k, 1), schema.Bounds(k, 2), ...
                    2 + double(threeLevels));
            end
            values = 2*(physical(:) - schema.Bounds(k, 1))/diff(schema.Bounds(k, :)) - 1;
        end
        handled(members) = true;
        units{end+1} = values; columns{end+1} = members; %#ok<AGROW>
    end
end

function [values, count] = latticeInside(degree, lower, upper, limit)
    % COUNT is the size of the whole lattice; it is not built above LIMIT.
    parts = numel(lower);
    count = exp(gammaln(degree + parts) - gammaln(degree + 1) - gammaln(parts));
    count = round(count);
    values = zeros(0, parts);
    if count > limit, return; end
    values = compositions(degree, parts)/degree;
    values = values(all(values >= lower - 1e-12 & values <= upper + 1e-12, 2), :);
end

function [values, count, status] = simplexCentroid(lower, upper, limit)
    % Subsets by size, then in lexicographic order: the vertices first.
    parts = numel(lower); remainder = 1 - sum(lower);
    values = zeros(0, parts); count = 0; status = "not-a-simplex";
    if any(upper < remainder + lower - 1e-12), return; end
    if remainder <= 5e-11                       % the lower bounds are the mixture
        values = lower; count = 1; status = "ok";
        return
    end
    count = 2^parts - 1; status = "too-large";
    if count > limit, return; end
    blocks = cell(parts, 1);
    for subset = 1:parts
        members = nchoosek(1:parts, subset);
        weights = zeros(size(members, 1), parts);
        rows = repmat((1:size(members, 1)).', 1, subset);
        weights(sub2ind(size(weights), rows, members)) = 1/subset;
        blocks{subset} = lower + remainder*weights;
    end
    values = vertcat(blocks{:}); status = "ok";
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
