function h = bootstrap(result, data, options)
    %bootstrap - Plot bootstrap confidence bands along the spectral axis
    %   H = patworks.plot.bootstrap(RESULT) answers "which variables matter
    %   beyond resampling noise?" for a result of
    %   patworks.modelSelection.bootstrapPLS (or bootstrapPCA). The original
    %   estimate is a line along the axis; the pointwise interval is a blue
    %   band and the wider simultaneous (studentised sup-t) band, which
    %   holds for all variables at once, is a lighter band behind it.
    %
    %   For VIP a coral dashed line marks the usual threshold of 1 and
    %   H.Data.Significant flags variables whose lower bound exceeds it; for
    %   coefficients and loadings a grey dotted zero line is drawn and
    %   Significant flags intervals that exclude zero.
    %
    %   H = patworks.plot.bootstrap(RESULT,D) takes the axis name and units
    %   from the SpectralData D (which must have one column per variable).
    %
    %   Options:
    %       Quantity  - "vip" (default when present), "coefficients",
    %                   "loadings" or "weights"
    %       Column    - response (VIP, coefficients) or component (loadings,
    %                   weights) to plot (default 1)
    %       Bands     - "both" (default), "pointwise" or "simultaneous";
    %                   Significant follows the narrowest band drawn
    %       Threshold - VIP threshold (default 1)
    %       Axis      - axis values (default RESULT.XAxis or 1:p)
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per variable (Axis, Estimate, Lower, Upper,
    %   SimultaneousLower, SimultaneousUpper, Significant).
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       result = patworks.modelSelection.bootstrapPLS(4, cal.X, cal.Y, ...
    %           NumBootstraps=200, Metadata=cal.metadata());
    %       patworks.plot.bootstrap(result, cal, Quantity="coefficients");
    %
    %   See also patworks.modelSelection.bootstrapPLS, patworks.plot.coefficients
    arguments
        result (1,1) struct
        data = []
        options.Quantity (1,1) string {mustBeMember(options.Quantity, ...
            ["auto","vip","coefficients","reg","loadings","weights"])} = "auto"
        options.Column (1,1) double {mustBeInteger, mustBePositive} = 1
        options.Bands (1,1) string {mustBeMember(options.Bands, ["both","pointwise","simultaneous"])} = "both"
        options.Threshold (1,1) double = 1
        options.Axis = []
        options.Title (1,1) string = missing
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    [field, label] = quantityField(result, options.Quantity);
    block = result.(field);
    estimate = block.Original;
    c = options.Column;
    if c > size(estimate, 2)
        error('patworks:plot:Column', 'The %s block has %d columns.', field, size(estimate, 2));
    end
    p = size(estimate, 1);
    estimate = estimate(:, c);
    lowerBound = block.Lower(:, c);
    upperBound = block.Upper(:, c);
    simLower = NaN(p, 1); simUpper = NaN(p, 1);
    if isfield(block, 'SimultaneousLower') && ~isempty(block.SimultaneousLower)
        simLower = block.SimultaneousLower(:, c);
        simUpper = block.SimultaneousUpper(:, c);
    end
    if options.Bands == "simultaneous" && all(isnan(simLower))
        error('patworks:plot:NoSimultaneous', 'The result holds no simultaneous sup-t bands.');
    end

    [x, xText] = axisFor(result, data, options.Axis, p);
    isVIP = field == "VIP";
    if options.Bands == "simultaneous"
        testLower = simLower; testUpper = simUpper;
    else
        testLower = lowerBound; testUpper = upperBound;
    end
    if isVIP
        significant = testLower > options.Threshold;
    else
        significant = testLower > 0 | testUpper < 0;
    end

    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "spectral", options.Visible);
    S = patworks.plotting.Style;
    tab10 = patworks.plotting.internal.colorMap('tab10');
    blue = tab10(1, :);
    level = 100 * result.Confidence;
    graphics = struct('Simultaneous', [], 'Pointwise', [], 'Reference', []);
    handles = gobjects(0, 1);
    if options.Bands ~= "pointwise" && ~all(isnan(simLower))
        graphics.Simultaneous = band(ax, x, simLower, simUpper, blue, 0.12, ...
            sprintf('%g %% simultaneous (sup-t)', level));
        handles(end+1, 1) = graphics.Simultaneous;
    end
    if options.Bands ~= "simultaneous"
        graphics.Pointwise = band(ax, x, lowerBound, upperBound, blue, 0.30, ...
            sprintf('%g %% pointwise (%s)', level, upper2(result)));
        handles(end+1, 1) = graphics.Pointwise;
    end
    limitLine = gobjects(0);   % the zero line is no limit
    if isVIP
        coral = patworks.plotting.internal.colorRgb(S.ThresholdColor);
        graphics.Reference = yline(ax, options.Threshold, '--', 'Color', coral, 'LineWidth', 1.2, ...
            'DisplayName', "VIP = " + patworks.plot.internal.formatValue(options.Threshold));
        handles(end+1, 1) = graphics.Reference;
        limitLine = graphics.Reference;
    else
        graphics.Reference = yline(ax, 0, ':', 'Color', S.ZeroLineColor, 'HandleVisibility', 'off');
    end
    graphics.Estimate = plot(ax, x, estimate, '-', 'Color', blue * 0.75, 'LineWidth', 1.5, ...
        'DisplayName', 'Estimate');
    handles(end+1, 1) = graphics.Estimate;
    patworks.plotting.internal.attachDataTips(graphics.Estimate, ...
        {'Lower', lowerBound; 'Upper', upperBound}, XLabel=xText, YLabel=label);
    ax.XLimitMethod = 'tight';
    patworks.plotting.internal.includeInLimits(ax, limitLine);

    graphics.Legend = [];
    if numel(handles) > 1
        graphics.Legend = patworks.plotting.internal.enableInteractiveLegend(ax, handles, ...
            get(handles, 'DisplayName'), 'Location', patworks.plotting.internal.chooseCorner(ax));
    end

    card = sprintf("%d of %d variables significant", nnz(significant), p);
    if isfield(result, 'NumValid')
        card(end+1, 1) = sprintf("%d bootstrap fits  ·  %s", result.NumValid, upper2(result));
    end
    graphics.Metrics = patworks.plot.internal.card(ax, card);

    titleText = options.Title;
    if ismissing(titleText)
        titleText = label + " with bootstrap bands";
    end
    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        subtitleText = string(result.Type);
        if isfield(result, 'NumComponents')
            unit = " LV";
            if string(result.Type) == "PCA"
                unit = " PC";
            end
            subtitleText = subtitleText + "  ·  " + string(result.NumComponents) + unit;
        end
        if size(block.Original, 2) > 1
            subtitleText = subtitleText + "  ·  column " + string(c);
        end
        if isa(data, 'patworks.SpectralData')
            subtitleText = subtitleText + "  ·  " + patworks.plot.internal.describeData(data);
        end
    end
    patworks.plot.internal.finish(ax, titleText, subtitleText, xText, label);

    data = table(x(:), estimate, lowerBound, upperBound, simLower, simUpper, significant, ...
        'VariableNames', {'Axis','Estimate','Lower','Upper','SimultaneousLower', ...
        'SimultaneousUpper','Significant'});
    critical = NaN;
    if isfield(block, 'SimultaneousCriticalValue') && numel(block.SimultaneousCriticalValue) >= c
        critical = block.SimultaneousCriticalValue(c);
    end
    info = struct('Quantity', field, 'Column', c, 'Confidence', result.Confidence, ...
        'Method', string(result.Method), 'Bands', options.Bands, ...
        'NumSignificant', nnz(significant), 'SimultaneousCriticalValue', critical, ...
        'Threshold', NaN);
    if isVIP
        info.Threshold = options.Threshold;
    end
    if isfield(result, 'NumValid')
        info.NumBootstraps = result.NumValid;
    end
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end

function [field, label] = quantityField(result, quantity)
    names = ["VIP", "RegressionCoefficients", "Loadings", "Weights"];
    labels = ["VIP", "Regression coefficient", "Loading", "Weight"];
    present = arrayfun(@(name) isfield(result, name) && isstruct(result.(name)), names);
    if ~any(present) || ~isfield(result, 'Confidence')
        error('patworks:plot:BootstrapResult', ...
            'Supply a result of bootstrapPLS or bootstrapPCA with VIP, coefficients or loadings.');
    end
    switch quantity
        case "auto"
            index = find(present, 1);
        case "vip"
            index = 1;
        case {"coefficients", "reg"}
            index = 2;
        case "loadings"
            index = 3;
        otherwise
            index = 4;
    end
    if ~present(index)
        error('patworks:plot:BootstrapResult', 'The result holds no bootstrapped %s.', quantity);
    end
    field = names(index);
    label = labels(index);
end

function [x, text] = axisFor(result, data, axis, p)
    text = "Variable";
    if ~isempty(axis)
        x = reshape(double(axis), [], 1);
    elseif isa(data, 'patworks.SpectralData')
        if data.NumVariables ~= p
            error('patworks:plot:Axis', 'D has %d variables but the bootstrap has %d.', ...
                data.NumVariables, p);
        end
        x = data.Axis(:);
        text = data.axisLabel();
    elseif isfield(result, 'XAxis') && numel(result.XAxis) == p
        x = reshape(double(result.XAxis), [], 1);
        if isfield(result, 'XAxisLabel') && strlength(string(result.XAxisLabel)) > 0 && ...
                string(result.XAxisLabel) ~= "Variable"
            text = "Axis (" + string(result.XAxisLabel) + ")";   % bootstrap stores the units
        end
    else
        x = (1:p).';
    end
    if numel(x) ~= p
        error('patworks:plot:Axis', 'Axis needs one value per variable (%d).', p);
    end
end

function handle = band(ax, x, low, high, color, alpha, name)
    % One patch over the variables with finite intervals.
    x = x(:).'; low = low(:).'; high = high(:).';
    keep = isfinite(x) & isfinite(low) & isfinite(high);
    x = x(keep); low = low(keep); high = high(keep);
    if isempty(x)
        x = NaN; low = NaN; high = NaN;
    end
    handle = fill(ax, [x, fliplr(x)], [high, fliplr(low)], color, 'FaceAlpha', alpha, ...
        'EdgeColor', 'none', 'DisplayName', name);
end

function text = upper2(result)
    text = upper(string(result.Method));
end
