function patterns = effectPatterns(schema, runs, groups, matrix)
    %effectPatterns - Response patterns of unit range that one model term causes
    %   PATTERNS = effectPatterns(SCHEMA, RUNS, GROUPS, X) lists, for every
    %   term group of a model, the shapes in which that term can change the
    %   response over the declared region, evaluated at the runs. RUNS is the
    %   table of physical runs, GROUPS comes from termGroups and X is the model
    %   matrix of the runs, with full column rank. Multiply a pattern by an
    %   effect size to get the mean response of the runs.
    %
    %   PATTERNS is a cell column, one runs-by-patterns matrix per group. It
    %   has no columns for the intercept and for a term without a usable
    %   pattern. The response changes by 1 from the lowest to the highest value
    %   of a pattern over the region.
    %
    %   Algorithm: a pattern is the product of one shape per unit (factor or
    %   mixture group) of the term. A shape is what the lower powers of its own
    %   unit cannot reproduce, centered on its mid-range, because those powers
    %   are tested in other rows:
    %     continuous, power k - the Chebyshev polynomial of degree k, which is
    %                           a multiple of x^k minus the lower powers that
    %                           make its range smallest
    %     categorical         - +1 at one label and -1 at another, for every
    %                           pair of labels
    %     mixture, degree 1   - every part minus the middle of its attainable
    %                           bounds
    %     mixture, degree 2   - every product of two parts minus its
    %                           least-squares fit on the parts over the vertices
    %                           and centroids of the region (mixtureRegion).
    %                           Such a difference is smallest at a vertex and
    %                           largest at a vertex or on an edge that trades
    %                           one of the two parts for the other: on larger
    %                           faces it has saddles only.
    %                           Squares of parts need no shape of their own:
    %                           x^2 is x minus products with the other parts
    %   A pattern counts only if the model can represent it at the runs. A
    %   model without the lower-order terms may represent none; then the plain
    %   powers, products and label indicators are used instead. The range of a
    %   product comes from the ranges of its shapes.
    %
    %   A mixture term above the second degree has no pattern, nor has a second
    %   degree term when the region has too many vertices to list its edges
    %   (more than 14 parts, for example), which the least-squares fit needs.
    %
    %   See also termGroups, mixtureRegion, patworks.doe.designPower
    coded = schema.encode(runs);
    values = coded{:, :};
    for source = groups.UnitSource(groups.IsMixtureUnit)
        % modelMatrix leaves out the last part. Take it as the rest to one, so
        % that rounding in the mixture sum does not count as a misfit.
        members = find(schema.MixtureGroups == schema.MixtureGroups(source));
        values(:, members(end)) = 1 - sum(values(:, members(1:end-1)), 2);
    end
    numRuns = size(values, 1);
    numGroups = size(groups.Signature, 1);
    patterns = repmat({zeros(numRuns, 0)}, numGroups, 1);
    [basis, ~] = qr(matrix, "econ");
    for g = 1:numGroups
        active = find(groups.Signature(g, :) > 0);
        if isempty(active), continue; end
        for centered = [true false]
            shapes = termShapes(schema, values, groups.UnitSource(active), ...
                groups.Signature(g, active), centered);
            misfit = shapes - basis*(basis.'*shapes);
            magnitude = sqrt(sum(shapes.^2, 1));
            usable = magnitude > 1e-8 & sqrt(sum(misfit.^2, 1)) <= 1e-8*magnitude;
            if any(usable)
                patterns{g} = shapes(:, usable);
                break
            end
        end
    end
end

function shapes = termShapes(schema, values, sources, degrees, centered)
    % All products of one shape per unit, scaled to unit range.
    shapes = ones(size(values, 1), 1); low = 1; high = 1;
    for u = 1:numel(sources)
        [shape, shapeLow, shapeHigh] = unitShapes(schema, values, sources(u), degrees(u), centered);
        if isempty(shapeLow)
            shapes = zeros(size(values, 1), 0);
            return
        end
        left = repmat(1:numel(low), 1, numel(shapeLow));
        right = repelem(1:numel(shapeLow), numel(low));
        shapes = shapes(:, left).*shape(:, right);
        corners = [low(left).*shapeLow(right); low(left).*shapeHigh(right); ...
            high(left).*shapeLow(right); high(left).*shapeHigh(right)];
        low = min(corners, [], 1); high = max(corners, [], 1);
    end
    shapes = shapes./(high - low);
end

function [shape, low, high] = unitShapes(schema, values, source, degree, centered)
    % Shapes of one unit at the runs, one per column, and their range.
    shape = zeros(size(values, 1), 0); low = zeros(1, 0); high = low;
    switch schema.Types(source)
        case "continuous"
            x = values(:, source); low = -1; high = 1;
            if centered
                shape = chebyshev(x, degree);
            else
                shape = x.^degree;
                if mod(degree, 2) == 0, low = 0; end
            end
        case "categorical"
            numLabels = numel(schema.Levels{source});
            if centered
                pairs = nchoosek(1:numLabels, 2);
                shape = double(values(:, source) == pairs(:, 1).') - ...
                    double(values(:, source) == pairs(:, 2).');
                high = ones(1, size(pairs, 1)); low = -high;
            else
                shape = double(values(:, source) == 1:numLabels);
                high = ones(1, numLabels); low = 0*high;
            end
        case "mixture"
            members = schema.MixtureGroups == schema.MixtureGroups(source);
            parts = values(:, members);
            lower = schema.Bounds(members, 1).'; upper = schema.Bounds(members, 2).';
            if degree == 1
                shape = parts;
                low = max(lower, 1 - (sum(upper) - upper));
                high = min(upper, 1 - (sum(lower) - lower));
            elseif degree == 2
                [shape, low, high] = blendingShapes(parts, lower, upper, centered);
            else
                return
            end
            if centered
                middle = (low + high)/2;
                shape = shape - middle; low = low - middle; high = high - middle;
            end
    end
end

function value = chebyshev(x, degree)
    % T(0) = 1, T(1) = x, T(k+1) = 2*x*T(k) - T(k-1); range -1 to 1.
    previous = ones(size(x)); value = x;
    for k = 2:degree
        [previous, value] = deal(value, 2*x.*value - previous);
    end
end

function [shape, low, high] = blendingShapes(parts, lower, upper, centered)
    % Products of two different parts, without the share of linear blending
    % when CENTERED, and their range over the region.
    shape = zeros(size(parts, 1), 0); low = zeros(1, 0); high = low;
    [points, ~, reached] = patworks.doe.internal.mixtureRegion(lower, upper, 2, 200000);
    if reached < 1, return; end        % too few points for the least-squares fit
    pairs = nchoosek(1:numel(lower), 2);
    shape = parts(:, pairs(:, 1)).*parts(:, pairs(:, 2));
    listed = points(:, pairs(:, 1)).*points(:, pairs(:, 2));
    if centered
        coefficients = points\listed;
        shape = shape - parts*coefficients;
        listed = listed - points*coefficients;
    end
    low = min(listed, [], 1); high = max(listed, [], 1);
    % Along an edge on which both parts move, the shape is concave: its peak
    % can lie between the listed points. Go there from every listed point.
    for p = 1:size(pairs, 1)
        first = pairs(p, 1); second = pairs(p, 2);
        both = points(:, first) + points(:, second);
        slope = 0;
        if centered, slope = coefficients(second, p) - coefficients(first, p); end
        peak = max((both + slope)/2, max(lower(first), both - upper(second)));
        peak = min(peak, min(upper(first), both - lower(second)));
        gain = peak.*(both - peak) - points(:, first).*points(:, second) + ...
            slope*(peak - points(:, first));
        high(p) = max(high(p), max(listed(:, p) + gain));
    end
end
