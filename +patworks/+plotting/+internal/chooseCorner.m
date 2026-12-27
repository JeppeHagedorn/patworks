function location = chooseCorner(ax, options)
    %chooseCorner - Pick the least-occupied axes region for legends or callouts
    %   LOC = chooseCorner(AX) inspects visible plotted series on AX in
    %   normalized [0,1]x[0,1] axes coordinates (interpolating line segments
    %   so straight strokes crossing a corner are counted) and returns the
    %   clearest region among Prefer.
    %
    %   Lines, points and filled histogram bars are weighed by the share of
    %   the plotted points they put in a region. Two other obstacles cost a
    %   fixed amount each, because one of them spoils a text however many
    %   samples are drawn: a visible text object (0.10, a sample label or a
    %   metrics card) and a limit line of xline or yline (0.04, with room for
    %   its label). Dotted constant lines are neutral references, like the
    %   grid, and do not count. Text sizes are estimated from the font size
    %   and the number of characters, so the call never asks MATLAB for a
    %   layout and gives the same answer before and after the first draw.
    %
    %   PointCost adds a fixed amount for every sample in the region (a point
    %   of a scatter or of markers without a line): with many samples the
    %   share of one is small, and a region could be chosen that hides a
    %   single outlier. The default is 0; the app windows use it
    %   (patworks.app.internal.placeLegend).
    %
    %   PlotSize is the size of the plot area in points that the text sizes
    %   are compared with ([360 260] by default).
    %
    %   Supply Exclude to avoid regions already taken by another annotation.

    arguments
        ax (1,1)
        options.Prefer (1,:) string = ["northeast", "northwest", "southeast", "southwest"]
        options.Exclude (1,:) string = strings(1, 0)
        options.BoxSize (1,2) double {mustBePositive, mustBeFinite} = [0.36, 0.24]
        options.PointCost (1,1) double {mustBeNonnegative, mustBeFinite} = 0
        options.PlotSize (1,2) double {mustBePositive, mustBeFinite} = [360, 260]
    end

    candidates = options.Prefer(~ismember(options.Prefer, options.Exclude));
    if isempty(candidates)
        candidates = options.Prefer;
    end
    if isempty(candidates) || ~isgraphics(ax, 'axes')
        location = "northeast";
        return
    end

    frame = axesFrame(ax);
    if isempty(frame)
        location = candidates(1);
        return
    end
    [u, v, isSample] = collectNormalizedPoints(ax, frame);
    obstacles = [textObstacles(ax, frame, options.PlotSize); lineObstacles(ax, frame)];

    w = min(0.48, options.BoxSize(1));
    h = min(0.45, options.BoxSize(2));
    nCand = numel(candidates);
    hitScore = zeros(nCand, 1);
    clearance = zeros(nCand, 1);

    for k = 1:nCand
        rect = regionBounds(candidates(k), w, h);
        crossed = obstacles(:, 1) <= rect(2) & obstacles(:, 2) >= rect(1) & ...
            obstacles(:, 3) <= rect(4) & obstacles(:, 4) >= rect(3);
        hitScore(k) = sum(obstacles(crossed, 5));
        if isempty(u)
            continue
        end
        inBox = u >= rect(1) & u <= rect(2) & v >= rect(3) & v <= rect(4);
        % Penalize interior hits heavily, plus a soft margin buffer around the box
        pad = 0.05;
        inBuffer = u >= (rect(1) - pad) & u <= (rect(2) + pad) & ...
                   v >= (rect(3) - pad) & v <= (rect(4) + pad);
        hitScore(k) = hitScore(k) + mean(inBox) + 0.20 * mean(inBuffer) + ...
            options.PointCost * nnz(inBox & isSample);

        cx = 0.5 * (rect(1) + rect(2));
        cy = 0.5 * (rect(3) + rect(4));
        clearance(k) = min(hypot(u - cx, v - cy));
    end

    % Minimize hitScore; break near-ties (within 0.005) by clearance, then Prefer order
    minHit = min(hitScore);
    nearBest = find(hitScore <= minHit + 0.005);
    if isscalar(nearBest)
        bestIdx = nearBest;
    else
        [~, rel] = max(clearance(nearBest) - 0.015 * (0:numel(nearBest)-1).');
        bestIdx = nearBest(rel);
    end
    location = candidates(bestIdx);
end

function rect = regionBounds(name, w, h)
    % Returns [uMin, uMax, vMin, vMax] in normalized axes coordinates
    switch lower(name)
        case "northwest"
            rect = [0.02, 0.02 + w, 0.98 - h, 0.98];
        case "northeast"
            rect = [0.98 - w, 0.98, 0.98 - h, 0.98];
        case "southwest"
            rect = [0.02, 0.02 + w, 0.02, 0.02 + h];
        case "southeast"
            rect = [0.98 - w, 0.98, 0.02, 0.02 + h];
        case "north"
            rect = [0.50 - 0.5 * w, 0.50 + 0.5 * w, 0.98 - h, 0.98];
        case "south"
            rect = [0.50 - 0.5 * w, 0.50 + 0.5 * w, 0.02, 0.02 + h];
        otherwise
            rect = [0.98 - w, 0.98, 0.98 - h, 0.98];
    end
end

function frame = axesFrame(ax)
    % Limits, scales and directions of the axes; [] when they are not numeric.
    frame = [];
    if ~isnumeric(ax.XLim) || ~isnumeric(ax.YLim)
        return
    end
    xl = double(ax.XLim);
    yl = double(ax.YLim);
    if numel(xl) ~= 2 || numel(yl) ~= 2 || ~all(isfinite([xl, yl])) || xl(2) <= xl(1) || yl(2) <= yl(1)
        return
    end
    frame = struct('X', xl, 'Y', yl, ...
        'XLog', strcmpi(string(ax.XScale), "log") && xl(1) > 0, ...
        'YLog', strcmpi(string(ax.YScale), "log") && yl(1) > 0, ...
        'XReverse', strcmpi(string(ax.XDir), "reverse"), ...
        'YReverse', strcmpi(string(ax.YDir), "reverse"));
end

function boxes = textObstacles(ax, frame, plotSize)
    % One row [uMin uMax vMin vMax penalty] per visible text inside the axes.
    % The size is nominal (a plot area of PLOTSIZE points, 0.5 em per
    % character), as the region sizes are.
    boxes = zeros(0, 5);
    handles = findall(ax, 'Type', 'text');
    decorations = [ax.Title; ax.Subtitle; ax.XLabel; ax.YLabel; ax.ZLabel];
    for k = 1:numel(handles)
        item = handles(k);
        if any(item == decorations) || strcmpi(string(item.Visible), "off") || isempty(item.String)
            continue
        end
        lines = splitlines(strjoin(reshape(string(item.String), 1, []), newline));
        characters = max(strlength(strip(lines)));
        if ~(characters > 0)
            continue
        end
        at = double(item.Position(1:2));
        switch lower(string(item.Units))
            case "data"
                at = [normalizeCoord(at(1), frame.X, frame.XLog, frame.XReverse), ...
                    normalizeCoord(at(2), frame.Y, frame.YLog, frame.YReverse)];
            case "normalized"
            otherwise
                continue
        end
        if ~all(isfinite(at)) || any(at < -0.02 | at > 1.02)
            continue
        end
        along = fromAnchor(item.HorizontalAlignment, 0.5 * item.FontSize * characters);
        across = fromAnchor(item.VerticalAlignment, 1.25 * item.FontSize * numel(lines));
        a = along([1 2 1 2]);
        b = across([1 1 2 2]);
        u = at(1) + (cosd(item.Rotation) * a - sind(item.Rotation) * b) / plotSize(1);
        v = at(2) + (sind(item.Rotation) * a + cosd(item.Rotation) * b) / plotSize(2);
        boxes(end+1, :) = [min(u), max(u), min(v), max(v), 0.10]; %#ok<AGROW>
    end
end

function range = fromAnchor(alignment, span)
    % From the anchor to both ends of a text SPAN points long.
    switch lower(string(alignment))
        case {"left", "bottom", "baseline"}
            range = [0, span];
        case {"right", "top", "cap"}
            range = [-span, 0];
        otherwise
            range = [-0.5, 0.5] * span;
    end
end

function boxes = lineObstacles(ax, frame)
    % One row [uMin uMax vMin vMax penalty] per visible limit line.
    boxes = zeros(0, 5);
    handles = findall(ax, 'Type', 'constantline');
    for k = 1:numel(handles)
        item = handles(k);
        value = item.Value;
        if strcmpi(string(item.Visible), "off") || strcmp(string(item.LineStyle), ":") || ...
                ~isnumeric(value) || ~isscalar(value)
            continue
        end
        margin = 0.01;
        if any(strlength(string(item.Label)) > 0)
            margin = 0.05;
        end
        if strcmpi(string(item.InterceptAxis), "x")
            at = normalizeCoord(double(value), frame.X, frame.XLog, frame.XReverse);
            box = [at - margin, at + margin, 0, 1];
        else
            at = normalizeCoord(double(value), frame.Y, frame.YLog, frame.YReverse);
            box = [0, 1, at - margin, at + margin];
        end
        if at >= 0 && at <= 1
            boxes(end+1, :) = [box, 0.04]; %#ok<AGROW>
        end
    end
end

function [uAll, vAll, sampleAll] = collectNormalizedPoints(ax, frame)
    % Points of every series, and which are samples (markers without a line).
    kids = ax.Children;
    uChunks = cell(numel(kids), 1);
    vChunks = cell(numel(kids), 1);
    sampleChunks = cell(numel(kids), 1);

    for i = 1:numel(kids)
        ch = kids(i);
        if ~isgraphics(ch) || strcmpi(string(ch.Visible), "off")
            continue
        end
        if isa(ch, 'matlab.graphics.illustration.subplot.Text') || isgraphics(ch, 'text') || isgraphics(ch, 'constantline') || isgraphics(ch, 'constantregion')
            continue
        end
        if isgraphics(ch, 'histogram')
            [xd, yd] = histogramPoints(ch);
        elseif isprop(ch, 'XData') && isprop(ch, 'YData')
            xd = ch.XData;
            yd = ch.YData;
        else
            continue
        end
        if ~(isnumeric(xd) || islogical(xd)) || ~(isnumeric(yd) || islogical(yd))
            continue
        end
        x = double(xd(:));
        y = double(yd(:));
        if numel(x) ~= numel(y) || isempty(x)
            continue
        end

        u = normalizeCoord(x, frame.X, frame.XLog, frame.XReverse);
        v = normalizeCoord(y, frame.Y, frame.YLog, frame.YReverse);

        % Densify sparse line segments so straight strokes across a box register
        if isgraphics(ch, 'line') && ~strcmpi(string(ch.LineStyle), "none") && numel(u) >= 2 && numel(u) <= 80
            [u, v] = densifyPolyline(u, v, 8);
        end
        keep = isfinite(u) & isfinite(v) & u >= -0.02 & u <= 1.02 & v >= -0.02 & v <= 1.02;
        uChunks{i} = u(keep);
        vChunks{i} = v(keep);
        alone = isgraphics(ch, 'scatter') || (isgraphics(ch, 'line') && ...
            strcmpi(string(ch.LineStyle), "none") && ~strcmpi(string(ch.Marker), "none"));
        sampleChunks{i} = repmat(alone, nnz(keep), 1);
    end

    uAll = vertcat(zeros(0, 1), uChunks{:});
    vAll = vertcat(zeros(0, 1), vChunks{:});
    sampleAll = vertcat(false(0, 1), sampleChunks{:});
end

function [x, y] = histogramPoints(handle)
    % A histogram has no XData: points over the filled area of every bar.
    x = zeros(0, 1);
    y = zeros(0, 1);
    edges = handle.BinEdges;
    if ~isnumeric(edges) || numel(edges) < 2
        return
    end
    edges = double(edges(:));
    height = double(handle.Values(:));
    filled = height > 0;
    low = edges([filled; false]);
    width = edges([false; filled]) - low;
    height = height(filled);
    [across, up] = meshgrid([1 3 5] / 6, linspace(0, 1, 8));
    x = reshape(low + width .* across(:).', [], 1);
    y = reshape(height .* up(:).', [], 1);
    if strcmpi(string(handle.Orientation), "horizontal")
        [x, y] = deal(y, x);
    end
end

function t = normalizeCoord(val, lims, isLog, isRev)
    if isLog
        pos = val > 0;
        t = nan(size(val));
        t(pos) = (log10(val(pos)) - log10(lims(1))) / max(eps, log10(lims(2)) - log10(lims(1)));
    else
        t = (val - lims(1)) / max(eps, lims(2) - lims(1));
    end
    if isRev
        t = 1 - t;
    end
end

function [uDense, vDense] = densifyPolyline(u, v, steps)
    alpha = linspace(0, 1, steps);
    du = u(2:end) - u(1:end-1);
    dv = v(2:end) - v(1:end-1);
    validSeg = isfinite(u(1:end-1)) & isfinite(v(1:end-1)) & isfinite(du) & isfinite(dv);
    uMat = u(1:end-1) + du .* alpha;
    vMat = v(1:end-1) + dv .* alpha;
    uMat = uMat(validSeg, :);
    vMat = vMat(validSeg, :);
    uDense = uMat(:);
    vDense = vMat(:);
end
