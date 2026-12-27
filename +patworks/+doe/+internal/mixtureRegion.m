function [points, dimension, reached] = mixtureRegion(lower, upper, maxDimension, limit)
    %mixtureRegion - Extreme vertices and face centroids of a bounded mixture
    %   [POINTS, DIMENSION, REACHED] = mixtureRegion(LOWER, UPPER, MAXDIMENSION,
    %   LIMIT) lists settings of a mixture whose parts sum to one and stay
    %   between LOWER and UPPER, one value per part: the vertices of that
    %   region, the centroids of its edges (MAXDIMENSION 1) and of its
    %   two-dimensional faces (MAXDIMENSION 2, the largest value allowed), and
    %   the overall centroid. Each centroid is the mean of the vertices of its
    %   face.
    %
    %   POINTS has one row per setting: vertices by descending fractions (part
    %   1 first), then the faces by dimension and by their vertices, then the
    %   overall centroid. DIMENSION is the dimension of the face behind every
    %   row: 0 for a vertex and that of the whole region for the overall
    %   centroid. A region that is a single setting gives that setting once.
    %
    %   REACHED is the largest face dimension that is complete with at most
    %   LIMIT points, MAXDIMENSION when nothing is missing. It is -1, and there
    %   are no points, when not even the vertices fit, when there are more than
    %   14 parts, or when no mixture satisfies the bounds. The function never
    %   raises because of the bounds.
    %
    %   Algorithm: a vertex has all parts but one at a bound. A face of
    %   dimension d has d + 1 free parts; the vertices that share the bounds of
    %   the other parts are its corners. More than d of them make the dimension
    %   exactly d, and a polygon in three free parts has at most six.
    %
    %   References:
    %     McLean, R.A. and Anderson, V.L. (1966). Extreme vertices design of
    %       mixture experiments. Technometrics 8, 447-454.
    %     Snee, R.D. and Marquardt, D.W. (1974). Extreme vertices designs for
    %       linear mixture models. Technometrics 16, 399-408.
    %
    %   See also candidateGrid, patworks.doe.design
    lower = reshape(lower, 1, []); upper = reshape(upper, 1, []);
    numParts = numel(lower);
    tolerance = 5e-11;                 % half of what FactorSchema.encode allows a sum
    points = zeros(0, numParts); dimension = zeros(0, 1); reached = -1;
    if numParts > 14, return; end
    vertices = listVertices(lower, upper, tolerance);
    numVertices = size(vertices, 1);
    if numVertices == 0, return; end
    if numVertices == 1
        points = vertices; dimension = 0; reached = maxDimension;
        return
    end
    if numVertices + 1 > limit, return; end

    regionDimension = rank(vertices - vertices(1, :), 1e-8);
    atLower = abs(vertices - lower) <= tolerance;
    atBound = atLower | abs(vertices - upper) <= tolerance;
    points = vertices; dimension = zeros(numVertices, 1); reached = 0;
    padded = [vertices; zeros(1, numParts)];
    complete = true;
    for d = 1:min(maxDimension, regionDimension - 1)
        fixedSets = nchoosek(1:numParts, numParts - 1 - d);
        faces = zeros(0, 6);           % vertex numbers, padded with numVertices + 1
        room = limit - size(points, 1) - 1;
        for k = 1:size(fixedSets, 1)
            fixed = fixedSets(k, :);
            found = facesWithFixedParts(atLower(:, fixed), atBound(:, fixed), d);
            faces = [faces; found]; %#ok<AGROW>
            if size(faces, 1) > room
                % A face with more parts at a bound is met more than once.
                faces = unique(faces, 'rows');
                complete = size(faces, 1) <= room;
                if ~complete, break; end
            end
        end
        if ~complete, break; end
        faces = unique(faces, 'rows');
        total = zeros(size(faces, 1), numParts);
        for corner = 1:6
            total = total + padded(faces(:, corner), :);
        end
        points = [points; total./sum(faces <= numVertices, 2)]; %#ok<AGROW>
        dimension = [dimension; repmat(d, size(faces, 1), 1)]; %#ok<AGROW>
        reached = d;
    end
    if complete, reached = maxDimension; end
    points(end+1, :) = mean(vertices, 1);
    dimension(end+1, 1) = regionDimension;
end

function vertices = listVertices(lower, upper, tolerance)
    % Every part in turn takes up what the others, all at a bound, leave.
    numParts = numel(lower);
    if numParts == 1
        vertices = ones(double(lower <= 1 + tolerance && upper >= 1 - tolerance), 1);
        return
    end
    atUpper = dec2bin(0:2^(numParts-1)-1, numParts - 1) == '1';
    numSettings = size(atUpper, 1);
    found = cell(numParts, 1);
    for j = 1:numParts
        others = [1:j-1, j+1:numParts];
        fixed = repmat(lower(others), numSettings, 1);
        high = repmat(upper(others), numSettings, 1);
        fixed(atUpper) = high(atUpper);
        rest = 1 - sum(fixed, 2);
        inside = rest >= lower(j) - tolerance & rest <= upper(j) + tolerance;
        rest(abs(rest - lower(j)) <= tolerance) = lower(j);
        rest(abs(rest - upper(j)) <= tolerance) = upper(j);
        settings = zeros(numSettings, numParts);
        settings(:, others) = fixed; settings(:, j) = rest;
        found{j} = settings(inside, :);
    end
    vertices = vertcat(found{:});
    if isempty(vertices), return; end
    % A vertex with all parts at a bound is found once per part. Equal ones
    % are merged by clusters per column, so that no rounding step can fall
    % between them.
    cluster = zeros(size(vertices));
    for j = 1:numParts
        [~, ~, cluster(:, j)] = uniquetol(vertices(:, j), 1e-9, 'DataScale', 1);
    end
    [~, first] = unique(-cluster, 'rows');
    vertices = vertices(first, :);
end

function faces = facesWithFixedParts(atLower, atBound, faceDimension)
    % Faces on which the given parts (columns) stay at their bounds, one row
    % per combination of bounds, with their vertex numbers in ascending order.
    faces = zeros(0, 6);
    rows = find(all(atBound, 2));
    if numel(rows) <= faceDimension, return; end
    [~, ~, pattern] = unique(double(atLower(rows, :))*2.^(0:size(atLower, 2)-1).');
    [pattern, order] = sort(pattern);
    rows = rows(order);
    count = accumarray(pattern, 1);
    start = cumsum([0; count(1:end-1)]);
    position = (1:numel(rows)).' - start(pattern);
    corners = repmat(size(atBound, 1) + 1, numel(count), max(6, max(count)));
    corners(sub2ind(size(corners), pattern, position)) = rows;
    % More than six corners arise only from vertices closer than the merging
    % distance; such a sliver is left out.
    faces = corners(count > faceDimension & count <= 6, 1:6);
end
