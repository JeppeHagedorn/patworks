function location = chooseCorner(ax, options)
    %chooseCorner - Pick the least-occupied axes region for legends or callouts
    %   LOC = chooseCorner(AX) inspects visible plotted series on AX in
    %   normalized [0,1]x[0,1] axes coordinates (interpolating line segments
    %   so straight strokes crossing a corner are counted) and returns the
    %   clearest region among Prefer.
    %
    %   Supply Exclude to avoid regions already taken by another annotation.

    arguments
        ax (1,1)
        options.Prefer (1,:) string = ["northeast", "northwest", "southeast", "southwest"]
        options.Exclude (1,:) string = strings(1, 0)
        options.BoxSize (1,2) double {mustBePositive, mustBeFinite} = [0.36, 0.24]
    end

    candidates = options.Prefer(~ismember(options.Prefer, options.Exclude));
    if isempty(candidates)
        candidates = options.Prefer;
    end
    if isempty(candidates) || ~isgraphics(ax, 'axes')
        location = "northeast";
        return
    end

    [u, v] = collectNormalizedPoints(ax);
    if isempty(u)
        location = candidates(1);
        return
    end

    w = min(0.48, options.BoxSize(1));
    h = min(0.45, options.BoxSize(2));
    nCand = numel(candidates);
    hitScore = zeros(nCand, 1);
    clearance = zeros(nCand, 1);

    for k = 1:nCand
        rect = regionBounds(candidates(k), w, h);
        inBox = u >= rect(1) & u <= rect(2) & v >= rect(3) & v <= rect(4);
        % Penalize interior hits heavily, plus a soft margin buffer around the box
        pad = 0.05;
        inBuffer = u >= (rect(1) - pad) & u <= (rect(2) + pad) & ...
                   v >= (rect(3) - pad) & v <= (rect(4) + pad);
        hitScore(k) = mean(inBox) + 0.20 * mean(inBuffer);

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

function [uAll, vAll] = collectNormalizedPoints(ax)
    uAll = zeros(0, 1);
    vAll = zeros(0, 1);
    xl = double(ax.XLim);
    yl = double(ax.YLim);
    if numel(xl) ~= 2 || numel(yl) ~= 2 || ~all(isfinite([xl, yl])) || xl(2) <= xl(1) || yl(2) <= yl(1)
        return
    end

    xLog = strcmpi(string(ax.XScale), "log") && xl(1) > 0;
    yLog = strcmpi(string(ax.YScale), "log") && yl(1) > 0;
    xRev = strcmpi(string(ax.XDir), "reverse");
    yRev = strcmpi(string(ax.YDir), "reverse");

    kids = ax.Children;
    uChunks = cell(numel(kids), 1);
    vChunks = cell(numel(kids), 1);

    for i = 1:numel(kids)
        ch = kids(i);
        if ~isgraphics(ch) || strcmpi(string(ch.Visible), "off")
            continue
        end
        if isa(ch, 'matlab.graphics.illustration.subplot.Text') || isgraphics(ch, 'text') || isgraphics(ch, 'constantline') || isgraphics(ch, 'constantregion')
            continue
        end
        if ~isprop(ch, 'XData') || ~isprop(ch, 'YData')
            continue
        end
        xd = ch.XData;
        yd = ch.YData;
        if ~(isnumeric(xd) || islogical(xd)) || ~(isnumeric(yd) || islogical(yd))
            continue
        end
        x = double(xd(:));
        y = double(yd(:));
        if numel(x) ~= numel(y) || isempty(x)
            continue
        end

        u = normalizeCoord(x, xl, xLog, xRev);
        v = normalizeCoord(y, yl, yLog, yRev);

        % Densify sparse line segments so straight strokes across a box register
        if isgraphics(ch, 'line') && ~strcmpi(string(ch.LineStyle), "none") && numel(u) >= 2 && numel(u) <= 80
            [u, v] = densifyPolyline(u, v, 8);
        end
        keep = isfinite(u) & isfinite(v) & u >= -0.02 & u <= 1.02 & v >= -0.02 & v <= 1.02;
        uChunks{i} = u(keep);
        vChunks{i} = v(keep);
    end

    uAll = vertcat(uChunks{:});
    vAll = vertcat(vChunks{:});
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
