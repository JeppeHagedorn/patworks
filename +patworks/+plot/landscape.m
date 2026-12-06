function h = landscape(Z, options)
    %landscape - Plot a two-dimensional landscape or image map
    %   H = patworks.plot.landscape(Z) draws the matrix Z as a colour map:
    %   rows of Z run along the y-axis and columns along the x-axis. It
    %   answers "where in the two-way plane is the signal?" for
    %   excitation-emission (EEM) fluorescence landscapes, residual
    %   landscapes of multiway models, and hyperspectral maps (an H-by-W
    %   image of a score, abundance or detection statistic).
    %
    %   H = patworks.plot.landscape(T,Sample=K) draws sample K of a
    %   three-way array T (samples in SampleMode, default 1).
    %   H = patworks.plot.landscape(S,Sample=K) does the same for a study
    %   struct with Tensor, SampleMode and Axes, such as
    %   patworks.datasets.loadStudy("dorrit"); the axes, their names
    %   (ModeNames) and units (AxisUnits) label the plot, and K may be one
    %   of S.SampleIDs. The first remaining mode runs along y, the second
    %   along x.
    %
    %   With XAxis or YAxis (or a study struct) the plot is a spectral
    %   landscape: y increases upwards and the aspect ratio is free. Without
    %   axes it is a pixel map: axis image, square pixels, row 1 at the top.
    %   Kind= overrides the choice. Missing values (NaN) are left blank.
    %
    %   Options:
    %       Sample      - sample (row number or SampleID) of a 3-way input
    %       SampleMode  - sample mode of a 3-way array (default 1, or S's)
    %       XAxis       - coordinate of each column of Z (default 1..W)
    %       YAxis       - coordinate of each row of Z (default 1..H)
    %       XLabel, YLabel - axis labels with units
    %       ColorLabel  - colorbar label with units
    %       Diverging   - signed values (residuals): perceptually uniform
    %                     orange-white-blue map centred on zero (default false;
    %                     otherwise viridis)
    %       ColorLimits - fixed colour limits [low high] (e.g. to share a
    %                     scale between maps)
    %       Contours    - number of contour levels, or a vector of levels
    %                     (default 0: none)
    %       Mask        - logical matrix the size of Z; flagged pixels are
    %                     outlined in coral (alarms, rejected pixels)
    %       MaskLabel   - what the mask marks, for the subtitle (default
    %                     "flagged")
    %       Kind        - "auto" (default), "spectral" or "image"
    %       Colorbar    - draw the colorbar (default true)
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per row of Z (Y, Values: the row of Z drawn);
    %   H.Info holds XAxis, YAxis, Range (finite min and max), NaNCount,
    %   ColorLimits, NumMasked, Kind and Sample.
    %
    %   Example:
    %       s = patworks.datasets.loadStudy("dorrit");
    %       patworks.plot.landscape(s, Sample=1, Contours=8);
    %       residual = squeeze(s.Tensor(1,:,:)) - squeeze(mean(s.Tensor, 1));
    %       patworks.plot.landscape(residual, XAxis=s.Axes{3}, YAxis=s.Axes{2}, ...
    %           XLabel="Excitation (nm)", YLabel="Emission (nm)", Diverging=true);
    %
    %   See also patworks.plot.multiwayLoadings, patworks.multiway.PARAFAC
    arguments
        Z
        options.Sample = []
        options.SampleMode double {mustBeScalarOrEmpty} = []
        options.XAxis double = []
        options.YAxis double = []
        options.XLabel (1,1) string = missing
        options.YLabel (1,1) string = missing
        options.ColorLabel (1,1) string = missing
        options.Diverging (1,1) logical = false
        options.ColorLimits double = []
        options.Contours double = 0
        options.Mask logical = logical.empty
        options.MaskLabel (1,1) string = "flagged"
        options.Kind (1,1) string {mustBeMember(options.Kind, ["auto","spectral","image"])} = "auto"
        options.Colorbar (1,1) logical = true
        options.Title (1,1) string = missing
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    [M, xAxis, yAxis, labels, sampleText, studyText] = resolveInput(Z, options);
    [m, n] = size(M);
    if isempty(xAxis)
        xAxis = 1:n;
    end
    if isempty(yAxis)
        yAxis = 1:m;
    end
    xAxis = reshape(double(xAxis), 1, []);
    yAxis = reshape(double(yAxis), 1, []);
    if numel(xAxis) ~= n || any(~isfinite(xAxis))
        error('patworks:plot:Axis', 'XAxis needs one finite value per column of Z (%d).', n);
    end
    if numel(yAxis) ~= m || any(~isfinite(yAxis))
        error('patworks:plot:Axis', 'YAxis needs one finite value per row of Z (%d).', m);
    end
    kind = options.Kind;
    if kind == "auto"
        kind = "image";
        if isstruct(Z) || ~isempty(options.XAxis) || ~isempty(options.YAxis)
            kind = "spectral";
        end
    end
    mask = options.Mask;
    if ~isempty(mask) && ~isequal(size(mask), [m n])
        error('patworks:plot:Mask', 'Mask must be a logical matrix of the size of Z (%d-by-%d).', m, n);
    end

    finite = M(isfinite(M));
    valueRange = [NaN NaN];
    if ~isempty(finite)
        valueRange = [min(finite), max(finite)];
    end
    limits = options.ColorLimits;
    if ~isempty(limits)
        if numel(limits) ~= 2 || ~all(isfinite(limits)) || limits(2) <= limits(1)
            error('patworks:plot:ColorLimits', 'ColorLimits must be [low high] with low < high.');
        end
        limits = reshape(limits, 1, 2);
    elseif options.Diverging
        top = max(abs(valueRange));
        if ~isfinite(top) || top == 0
            top = 1;
        end
        limits = [-top top];
    else
        limits = valueRange;
        if ~all(isfinite(limits))
            limits = [0 1];
        elseif limits(2) == limits(1)
            limits = limits + [-0.5 0.5] * max(1, abs(limits(1)));
        end
    end

    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "wide", options.Visible);
    patworks.plotting.internal.styleAxes(ax, Mode="image");
    grid(ax, 'off');
    S = patworks.plotting.Style;
    xEdges = pixelEdges(xAxis);
    yEdges = pixelEdges(yAxis);
    graphics = struct();
    if isUniform(xAxis) && isUniform(yAxis)
        graphics.Image = imagesc(ax, xAxis([1 end]), yAxis([1 end]), M, ...
            'AlphaData', double(~isnan(M)));
    else
        % Unevenly spaced axes: one flat-coloured cell per value.
        % Face (i,j) takes the colour and alpha of vertex (i,j); the extra
        % last row and column of vertex data are padding.
        [gx, gy] = meshgrid(xEdges, yEdges);
        colorData = NaN(m + 1, n + 1);
        colorData(1:m, 1:n) = M;
        alphaData = zeros(m + 1, n + 1);
        alphaData(1:m, 1:n) = double(~isnan(M));
        graphics.Image = surface(ax, gx, gy, zeros(size(gx)), colorData, 'FaceColor', 'flat', ...
            'EdgeColor', 'none', 'FaceAlpha', 'flat', 'AlphaData', alphaData, ...
            'AlphaDataMapping', 'none');
    end
    if options.Diverging
        colormap(ax, patworks.plot.internal.divergingMap());
    else
        colormap(ax, patworks.plotting.internal.colorMap('viridis'));
    end
    clim(ax, limits);

    graphics.Contours = [];
    levels = options.Contours;
    if ~isempty(levels) && ~(isscalar(levels) && levels == 0) && ~isempty(finite)
        if isscalar(levels)
            if levels ~= round(levels) || levels < 0
                error('patworks:plot:Contours', 'Contours must be a level count or a vector of levels.');
            end
            levels = linspace(valueRange(1), valueRange(2), levels + 2);
            levels = levels(2:end-1);
        end
        levels = reshape(levels, 1, []);
        if isscalar(levels)
            levels = [levels levels];   % contour reads a scalar as a count
        end
        [~, graphics.Contours] = contour(ax, xAxis, yAxis, M, levels, ...
            'LineColor', [0.25 0.25 0.25], 'LineWidth', 0.5, 'HandleVisibility', 'off');
    end

    graphics.Mask = [];
    numMasked = 0;
    if ~isempty(mask)
        numMasked = nnz(mask);
        [xs, ys] = maskOutline(mask, xEdges, yEdges);
        if ~isempty(xs)
            coral = patworks.plotting.internal.colorRgb(S.ThresholdColor);
            graphics.Mask = plot(ax, xs, ys, '-', 'Color', coral, 'LineWidth', 1.3, ...
                'DisplayName', options.MaskLabel);
        end
    end

    graphics.Colorbar = [];
    colorText = options.ColorLabel;
    if ismissing(colorText)
        colorText = labels.Color;
    end
    if options.Colorbar
        graphics.Colorbar = colorbar(ax);
        graphics.Colorbar.Label.String = colorText;
        graphics.Colorbar.Label.Interpreter = 'none';
        graphics.Colorbar.FontSize = S.ColorbarFontSize;
    end

    xlim(ax, sort(xEdges([1 end])));
    ylim(ax, sort(yEdges([1 end])));
    if kind == "image"
        ax.DataAspectRatio = [1 1 1];
        ax.YDir = 'reverse';
    else
        ax.DataAspectRatioMode = 'auto';
        ax.YDir = 'normal';
    end

    xText = options.XLabel;
    if ismissing(xText)
        xText = labels.X;
        if kind == "image" && isempty(options.XAxis) && ~isstruct(Z)
            xText = "Pixel column";
        end
    end
    yText = options.YLabel;
    if ismissing(yText)
        yText = labels.Y;
        if kind == "image" && isempty(options.YAxis) && ~isstruct(Z)
            yText = "Pixel row";
        end
    end
    titleText = options.Title;
    if ismissing(titleText)
        if strlength(sampleText) > 0
            titleText = "Landscape of sample " + sampleText;
        elseif kind == "image"
            titleText = "Map";
        else
            titleText = "Landscape";
        end
    end
    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        pieces = strings(1, 0);
        if strlength(studyText) > 0
            pieces(end+1) = studyText;
        end
        pieces(end+1) = sprintf("%d × %d", m, n);
        if ~isempty(finite)
            pieces(end+1) = "range " + patworks.plot.internal.formatValue(valueRange(1)) + " to " + ...
                patworks.plot.internal.formatValue(valueRange(2));
        end
        nanCount = nnz(isnan(M));
        if nanCount > 0
            pieces(end+1) = string(nanCount) + " missing";
        end
        if ~isempty(mask)
            pieces(end+1) = string(numMasked) + " " + options.MaskLabel + " (coral outline)";
        end
        subtitleText = strjoin(pieces, "  ·  ");
    end
    patworks.plot.internal.finish(ax, titleText, subtitleText, xText, yText);

    data = table(yAxis(:), M, 'VariableNames', {'Y', 'Values'});
    info = struct('XAxis', xAxis, 'YAxis', yAxis, 'Range', valueRange, 'NaNCount', nnz(isnan(M)), ...
        'ColorLimits', limits, 'NumMasked', numMasked, 'Kind', kind, 'Sample', sampleText, ...
        'Diverging', options.Diverging);
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end

function [M, xAxis, yAxis, labels, sampleText, studyText] = resolveInput(Z, options)
    % The matrix to draw, its axes and default labels.
    xAxis = options.XAxis;
    yAxis = options.YAxis;
    labels = struct('X', "", 'Y', "", 'Color', "Value");
    sampleText = "";
    studyText = "";
    if isstruct(Z)
        if ~isscalar(Z) || ~isfield(Z, 'Tensor') || ndims(Z.Tensor) ~= 3
            error('patworks:plot:Landscape', ...
                'A study struct needs a three-way Tensor (e.g. loadStudy("dorrit")).');
        end
        T = double(Z.Tensor);
        sampleMode = options.SampleMode;
        if isempty(sampleMode)
            sampleMode = 1;
            if isfield(Z, 'SampleMode')
                sampleMode = Z.SampleMode;
            end
        end
        ids = [];
        if isfield(Z, 'SampleIDs')
            ids = string(Z.SampleIDs(:));
        end
        [M, row, others] = sampleSlice(T, sampleMode, options.Sample, ids);
        sampleText = string(row);
        if ~isempty(ids)
            sampleText = ids(row);
        end
        names = ["Mode " + string(others(1)), "Mode " + string(others(2))];
        units = ["", ""];
        if isfield(Z, 'ModeNames') && numel(Z.ModeNames) >= 3
            modeNames = string(Z.ModeNames);
            names = modeNames(others);
            names = upper(extractBefore(names, 2)) + extractAfter(names, 1);
        end
        if isfield(Z, 'AxisUnits') && numel(Z.AxisUnits) >= 3
            axisUnits = string(Z.AxisUnits);
            units = axisUnits(others);
        end
        if isfield(Z, 'Axes') && numel(Z.Axes) >= 3
            if isempty(yAxis)
                yAxis = Z.Axes{others(1)};
            end
            if isempty(xAxis)
                xAxis = Z.Axes{others(2)};
            end
        end
        labels.Y = withUnits(names(1), units(1));
        labels.X = withUnits(names(2), units(2));
        labels.Color = "Intensity";
        if isfield(Z, 'Name')
            studyText = string(Z.Name) + " (n = " + string(size(T, sampleMode)) + ")";
        end
    elseif isnumeric(Z) && ndims(Z) == 3
        sampleMode = options.SampleMode;
        if isempty(sampleMode)
            sampleMode = 1;
        end
        [M, row] = sampleSlice(double(Z), sampleMode, options.Sample, []);
        sampleText = string(row);
        labels.X = "Column";
        labels.Y = "Row";
    elseif isnumeric(Z) && ismatrix(Z) && ~isempty(Z)
        M = double(Z);
        labels.X = "Column";
        labels.Y = "Row";
    else
        error('patworks:plot:Landscape', ...
            'Supply a numeric matrix, a three-way array with Sample=, or a study struct with Tensor.');
    end
end

function [M, row, others] = sampleSlice(T, sampleMode, sample, ids)
    % One sample of a three-way array as a matrix of the other two modes.
    if ~any(sampleMode == 1:3)
        error('patworks:plot:SampleMode', 'SampleMode must be 1, 2 or 3.');
    end
    count = size(T, sampleMode);
    if isempty(sample)
        sample = 1;
    end
    if isnumeric(sample) && isscalar(sample)
        row = sample;
        if row ~= round(row) || row < 1 || row > count
            error('patworks:plot:Sample', 'Sample must be a row from 1 to %d.', count);
        end
    else
        row = [];
        if ~isempty(ids)
            row = find(ids == string(sample), 1);
        end
        if isempty(row)
            error('patworks:plot:Sample', 'Sample "%s" is not one of the SampleIDs.', ...
                strjoin(string(sample), ", "));
        end
    end
    others = setdiff(1:3, sampleMode);
    permuted = permute(T, [sampleMode others]);
    M = reshape(permuted(row, :, :), size(permuted, 2), size(permuted, 3));
end

function text = withUnits(name, units)
    text = name;
    if strlength(units) > 0
        text = text + " (" + units + ")";
    end
end

function tf = isUniform(values)
    tf = true;
    if numel(values) > 2
        steps = diff(values);
        tf = max(abs(steps - steps(1))) <= 1e-6 * max(abs(steps(1)), eps);
    end
end

function edges = pixelEdges(values)
    % Cell boundaries half-way between neighbouring coordinates.
    if isscalar(values)
        edges = values + [-0.5 0.5];
        return
    end
    middle = (values(1:end-1) + values(2:end)) / 2;
    edges = [values(1) - (values(2) - values(1)) / 2, middle, ...
        values(end) + (values(end) - values(end-1)) / 2];
end

function [xs, ys] = maskOutline(mask, xEdges, yEdges)
    % Line segments (NaN-separated) along the border of the flagged pixels.
    [m, n] = size(mask);
    padded = false(m + 2, n + 2);
    padded(2:end-1, 2:end-1) = mask;
    horizontal = padded(1:end-1, 2:end-1) ~= padded(2:end, 2:end-1);   % (m+1)-by-n
    [r, c] = find(horizontal);
    xh = [toRow(xEdges(c)); toRow(xEdges(c + 1)); NaN(1, numel(c))];
    yh = [toRow(yEdges(r)); toRow(yEdges(r)); NaN(1, numel(r))];
    vertical = padded(2:end-1, 1:end-1) ~= padded(2:end-1, 2:end);     % m-by-(n+1)
    [r, c] = find(vertical);
    xv = [toRow(xEdges(c)); toRow(xEdges(c)); NaN(1, numel(c))];
    yv = [toRow(yEdges(r)); toRow(yEdges(r + 1)); NaN(1, numel(r))];
    xs = [xh(:); xv(:)];
    ys = [yh(:); yv(:)];
end

function v = toRow(v)
    v = reshape(v, 1, []);
end
