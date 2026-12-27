function h = effects(results, data, options)
    %effects - Plot partial dependence and accumulated local effect curves
    %   H = patworks.plot.effects(R) answers "how does the prediction change
    %   as one input variable changes?". R is the result of
    %   patworks.explain.partialDependence (PDP) or
    %   patworks.explain.accumulatedLocalEffects (ALE), or a cell array of
    %   such results for one or two features, e.g. {pdp, ale}.
    %
    %   A PDP is drawn as a line over its grid with the individual
    %   conditional expectation (ICE) curves of the reference rows faint
    %   behind it ("Single samples (ICE)" in the legend). An ALE is drawn as
    %   a line with markers at the bin centres; it is centred on zero (grey
    %   dotted line), and bins without data are left as gaps. When a PDP is
    %   drawn together with an ALE, the PDP and its ICE curves are centred
    %   on the PDP mean so both share one scale.
    %
    %   H = patworks.plot.effects(R,D) adds a rug of the feature's values
    %   in D (the reference rows: SpectralData or matrix) along the bottom,
    %   so effects far from the data are easy to spot, and takes the axis
    %   and response units from a SpectralData D.
    %
    %   These curves describe the fitted model under an intervention on one
    %   raw variable; they are not causal effects, and changing one channel
    %   of a spectrum alone can create spectra that never occur.
    %
    %   Options:
    %       ICE          - draw ICE curves of a PDP (default true)
    %       MaxICE       - most ICE curves drawn (default 200)
    %       Centered     - centre the PDP on its mean (default: only when
    %                      an ALE is drawn too)
    %       Rug          - draw the rug when D is given (default true)
    %       FeatureLabel - x-axis label (default from the feature and D)
    %       YLabel       - y-axis label (default from D's response)
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per drawn curve point (Curve, Kind, Feature, X,
    %   Value); H.Info holds Features, Kinds, Centered, Ranges (max - min of
    %   each curve), NumICE and HasGaps.
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       model = fit(patworks.regression.PLS(NumComponents=4), cal);
    %       pdp = patworks.explain.partialDependence(model, cal.X(1:20,:), Feature=462);
    %       ale = patworks.explain.accumulatedLocalEffects(model, cal.X(1:20,:), Feature=462);
    %       patworks.plot.effects({pdp, ale}, cal.rows(1:20), ICE=false);
    %
    %   See also patworks.explain.partialDependence,
    %       patworks.explain.accumulatedLocalEffects, patworks.plot.shapley
    arguments
        results
        data = []
        options.ICE (1,1) logical = true
        options.MaxICE (1,1) double {mustBeInteger, mustBeNonnegative} = 200
        options.Centered logical {mustBeScalarOrEmpty} = logical.empty
        options.Rug (1,1) logical = true
        options.FeatureLabel (1,1) string = missing
        options.YLabel (1,1) string = missing
        options.Title (1,1) string = missing
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    if isstruct(results) && isscalar(results)
        results = {results};
    end
    if ~iscell(results) || isempty(results)
        error('patworks:plot:EffectsResult', ...
            'Supply a partialDependence or accumulatedLocalEffects result, or a cell array of them.');
    end
    results = reshape(results, 1, []);
    count = numel(results);
    kinds = strings(1, count);
    features = zeros(1, count);
    for k = 1:count
        r = results{k};
        if isstruct(r) && isscalar(r) && all(isfield(r, {'Grid', 'PartialDependence', 'ICE', 'Feature'}))
            kinds(k) = "PDP";
        elseif isstruct(r) && isscalar(r) && all(isfield(r, {'BinCenters', 'Effects', 'Feature'}))
            kinds(k) = "ALE";
        else
            error('patworks:plot:EffectsResult', ...
                'Supply a partialDependence or accumulatedLocalEffects result, or a cell array of them.');
        end
        features(k) = r.Feature;
    end
    uniqueFeatures = unique(features, 'stable');
    if numel(uniqueFeatures) > 2
        error('patworks:plot:Features', 'Draw the effects of at most two features in one plot.');
    end
    centered = options.Centered;
    if isempty(centered)
        centered = any(kinds == "ALE");
    end

    d = [];
    if ~isempty(data)
        d = patworks.plot.internal.asData(data);
        if d.NumVariables < max(features)
            error('patworks:plot:Data', 'D has %d variables; the effects use variable %d.', ...
                d.NumVariables, max(features));
        end
    end
    featureNames = strings(1, numel(uniqueFeatures));
    for k = 1:numel(uniqueFeatures)
        featureNames(k) = "variable " + string(uniqueFeatures(k));
        if ~isempty(d) && ~isequal(d.Axis, 1:d.NumVariables)
            featureNames(k) = featureNames(k) + " (" + d.AxisName + " " + ...
                patworks.plot.internal.formatValue(d.Axis(uniqueFeatures(k)));
            if strlength(d.AxisUnits) > 0
                featureNames(k) = featureNames(k) + " " + d.AxisUnits;
            end
            featureNames(k) = featureNames(k) + ")";
        end
    end
    units = "";
    responseName = "prediction";
    if ~isempty(d) && d.NumResponses >= 1
        units = d.ResponseUnits(1);
        responseName = "predicted " + d.ResponseNames(1);
    end
    unitText = "";
    if strlength(units) > 0
        unitText = " (" + units + ")";
    end

    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "wide", options.Visible);
    S = patworks.plotting.Style;
    tab10 = patworks.plotting.internal.colorMap('tab10');
    palette = tab10([1 2 3 5 6 9], :);
    graphics = struct('Curves', gobjects(count, 1), 'ICE', [], 'Zero', [], 'Rug', [], ...
        'Legend', [], 'Metrics', []);
    curveNames = strings(count, 1);
    ranges = zeros(1, count);
    numICE = 0;
    hasGaps = false;
    tables = cell(count, 1);
    iceHandles = gobjects(0, 1);
    for k = 1:count
        r = results{k};
        color = palette(mod(k - 1, size(palette, 1)) + 1, :);
        slot = find(uniqueFeatures == features(k), 1);
        curveNames(k) = kinds(k);
        if numel(uniqueFeatures) > 1 || count > 2
            curveNames(k) = kinds(k) + " · " + featureNames(slot);
        end
        if kinds(k) == "PDP"
            x = double(r.Grid(:));
            y = double(r.PartialDependence(:));
            pdMean = 0;
            if centered
                pdMean = mean(y);
            end
            y = y - pdMean;
            if options.ICE && options.MaxICE > 0 && ~isempty(r.ICE)
                curves = double(r.ICE(1:min(size(r.ICE, 1), options.MaxICE), :)) - pdMean;
                numCurves = size(curves, 1);
                xx = repmat([x; NaN], 1, numCurves);
                yy = [curves.'; NaN(1, numCurves)];
                iceHandles(end+1, 1) = plot(ax, xx(:), yy(:), '-', 'Color', [color 0.18], ...
                    'LineWidth', 0.6, 'HandleVisibility', 'off'); %#ok<AGROW>
                numICE = numICE + numCurves;
            end
            graphics.Curves(k) = plot(ax, x, y, '-o', 'Color', color, 'LineWidth', 2, ...
                'MarkerSize', 4, 'MarkerFaceColor', color, 'DisplayName', curveNames(k));
        else
            x = double(r.BinCenters(:));
            y = double(r.Effects(:));
            if isfield(r, 'HasGaps') && r.HasGaps
                hasGaps = true;
            end
            graphics.Curves(k) = plot(ax, x, y, '-s', 'Color', color, 'LineWidth', 2, ...
                'MarkerSize', 5, 'MarkerFaceColor', color, 'DisplayName', curveNames(k));
        end
        patworks.plotting.internal.attachDataTips(graphics.Curves(k), {}, ...
            XLabel="Value of " + featureNames(slot), YLabel=kinds(k));
        ranges(k) = max(y) - min(y);
        tables{k} = table(repmat(curveNames(k), numel(x), 1), repmat(kinds(k), numel(x), 1), ...
            repmat(features(k), numel(x), 1), x, y, ...
            'VariableNames', {'Curve', 'Kind', 'Feature', 'X', 'Value'});
    end
    graphics.ICE = iceHandles;
    if centered || any(kinds == "ALE")
        graphics.Zero = yline(ax, 0, ':', 'Color', S.ZeroLineColor, 'HandleVisibility', 'off');
    end

    ax.XLimitMethod = 'padded';   % no marker on the frame
    ax.YLimitMethod = 'padded';

    % Rug of the feature values in D along the bottom of the axes.
    if options.Rug && ~isempty(d)
        limits = ylim(ax);
        rugHeight = 0.04 * diff(limits);
        bottom = limits(1) - rugHeight;
        rug = gobjects(0, 1);
        for k = 1:numel(uniqueFeatures)
            v = unique(d.X(:, uniqueFeatures(k)));
            xx = [v.'; v.'; NaN(1, numel(v))];
            yy = repmat([bottom; bottom + rugHeight; NaN], 1, numel(v));
            rug(end+1, 1) = plot(ax, xx(:), yy(:), '-', 'Color', [0.35 0.35 0.35 0.7], ...
                'LineWidth', 0.8, 'HandleVisibility', 'off'); %#ok<AGROW>
        end
        graphics.Rug = rug;
        ylim(ax, [bottom, limits(2)]);
    end

    cardLines = strings(0, 1);
    for k = 1:min(count, 4)
        cardLines(end+1, 1) = curveNames(k) + " range " + ...
            patworks.plot.internal.formatValue(ranges(k)) + " " + units; %#ok<AGROW>
    end
    graphics.Metrics = patworks.plot.internal.card(ax, strip(cardLines));
    series = graphics.Curves;
    seriesNames = curveNames;
    if ~isempty(iceHandles)
        iceHandles(1).HandleVisibility = 'on';
        series = [series; iceHandles(1)];
        seriesNames(end+1, 1) = "Single samples (ICE)";
    end
    if numel(series) > 1
        graphics.Legend = patworks.plotting.internal.enableInteractiveLegend(ax, ...
            series, cellstr(seriesNames), ...
            'Location', patworks.plot.internal.legendCorner(ax, graphics.Metrics));
    end

    titleText = options.Title;
    if ismissing(titleText)
        if all(kinds == "PDP")
            titleText = "Partial dependence";
        elseif all(kinds == "ALE")
            titleText = "Accumulated local effects";
        else
            titleText = "Partial dependence and accumulated local effects";
        end
    end
    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        pieces = strings(1, 0);
        first = results{1};
        if isfield(first, 'Provenance') && isfield(first.Provenance, 'ModelClass')
            parts = split(string(first.Provenance.ModelClass), ".");
            pieces(end+1) = parts(end);
        end
        if any(kinds == "PDP")
            pdp = results{find(kinds == "PDP", 1)};
            pieces(end+1) = string(pdp.ReferenceCount) + " reference rows";
        elseif isfield(first, 'BinCounts')
            pieces(end+1) = string(sum(first.BinCounts)) + " reference rows";
        end
        pieces(end+1) = "interventional, not causal";
        subtitleText = strjoin(pieces, "  ·  ");
    end
    xText = options.FeatureLabel;
    if ismissing(xText)
        if isscalar(uniqueFeatures)
            xText = "Value of " + featureNames(1);
        else
            xText = "Variable value";
        end
    end
    yText = options.YLabel;
    if ismissing(yText)
        if centered || all(kinds == "ALE")
            yText = "Centred effect on " + responseName + unitText;
        else
            yText = upper(extractBefore(responseName, 2)) + extractAfter(responseName, 1) + unitText;
        end
    end
    patworks.plot.internal.finish(ax, titleText, subtitleText, xText, yText);

    data = vertcat(tables{:});
    info = struct('Features', uniqueFeatures, 'Kinds', kinds, 'Centered', centered, ...
        'Ranges', ranges, 'NumICE', numICE, 'HasGaps', hasGaps);
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end
