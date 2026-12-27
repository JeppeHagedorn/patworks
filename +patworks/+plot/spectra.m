function h = spectra(data, options)
    %spectra - Plot spectra against their axis
    %   H = patworks.plot.spectra(D) draws every spectrum in the SpectralData
    %   D against its axis, labelled with the axis name and units.
    %
    %   H = patworks.plot.spectra(X,Axis=AXIS) accepts a plain matrix.
    %
    %   Options:
    %       ColorBy  - a response name, a Samples column (e.g. "Batch"),
    %                  "role", or a vector with one value per spectrum
    %       Summary  - "none" (default) or "mean": mean +/- 1 SD per group
    %       Exclude  - N-by-2 axis ranges to shade, e.g. [1720 1898]
    %       YLabel   - signal label (default D.Info.SignalLabel, else
    %                  D.Info.Signal, else "Intensity" on a Raman axis,
    %                  else "Signal")
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per spectrum (SampleID, and Color, ColorMissing
    %   with ColorBy) or per group with Summary="mean". Spectra without a
    %   ColorBy value are drawn in light grey (a "(missing)" group).
    %
    %   Example:
    %       d = patworks.datasets.load("tablets");
    %       patworks.plot.spectra(d.role("calibration"), ColorBy="API", Exclude=[1720 1898]);
    %
    %   See also patworks.plot.preprocessing, patworks.plot.Plot
    arguments
        data
        options.Axis = []
        options.ColorBy = []
        options.Summary (1,1) string {mustBeMember(options.Summary, ["none","mean"])} = "none"
        options.Exclude (:,2) double = zeros(0, 2)
        options.YLabel (1,1) string = missing
        options.Title (1,1) string = "Spectra"
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    d = patworks.plot.internal.asData(data, options.Axis);
    spec = patworks.plot.internal.colorSpec(d, options.ColorBy);
    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "spectral", options.Visible);
    graphics = struct();
    graphics.Excluded = patworks.plot.internal.shadeRegions(ax, options.Exclude);

    if options.Summary == "mean"
        [graphics.Lines, graphics.Bands, labels, data] = meanBands(ax, d, spec);
    else
        [graphics.Lines, labels, graphics.Colorbar] = ...
            patworks.plot.internal.drawSpectra(ax, d.Axis, d.X, spec);
        data = table(d.SampleID, 'VariableNames', {'SampleID'});
        data = patworks.plot.internal.addColorColumns(data, spec);
    end
    ax.XLimitMethod = 'tight';
    graphics.Legend = [];
    if numel(labels) > 1
        location = 'best';
        if d.NumSamples > 200
            location = 'northeast';
        end
        graphics.Legend = patworks.plotting.internal.enableInteractiveLegend(ax, ...
            graphics.Lines, cellstr(labels), 'Location', location);
    end

    yText = patworks.plot.internal.signalLabel(d, options.YLabel);
    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        subtitleText = patworks.plot.internal.describeData(d);
        if options.Summary == "mean"
            subtitleText = subtitleText + "  ·  mean ± 1 SD";
        end
    end
    patworks.plot.internal.finish(ax, options.Title, subtitleText, d.axisLabel(), yText);
    info = struct('NumSpectra', d.NumSamples, 'AxisRange', [min(d.Axis) max(d.Axis)], ...
        'Exclude', options.Exclude, 'ColorKind', spec.Kind);
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end

function [lines, bands, labels, data] = meanBands(ax, d, spec)
    if spec.Kind == "categorical"
        groups = spec.Groups;
        membership = spec.Values;
        names = patworks.plot.internal.groupNames(groups, spec.Label);
    else
        groups = "All";
        names = groups;
        membership = repmat("All", d.NumSamples, 1);
    end
    lines = gobjects(0, 1); bands = gobjects(0, 1); labels = strings(0, 1);
    count = zeros(numel(groups), 1);
    meanSpectra = zeros(numel(groups), d.NumVariables);
    sdSpectra = zeros(numel(groups), d.NumVariables);
    extra = 0;
    for k = 1:numel(groups)
        rows = membership == groups(k);
        count(k) = nnz(rows);
        mu = mean(d.X(rows, :), 1);
        sd = std(d.X(rows, :), 0, 1);
        if count(k) < 2
            sd = zeros(size(mu));
        end
        meanSpectra(k, :) = mu; sdSpectra(k, :) = sd;
        color = patworks.plot.internal.roleStyle(groups(k), extra + 1, groups);
        if ~patworks.plot.internal.isStandardRole(groups(k))
            extra = extra + 1;   % same colours as scores and outlierMap
        end
        bands(end+1, 1) = fill(ax, [d.Axis, fliplr(d.Axis)], [mu + sd, fliplr(mu - sd)], ...
            color, 'FaceAlpha', 0.18, 'EdgeColor', 'none', 'HandleVisibility', 'off'); %#ok<AGROW>
        lines(end+1, 1) = plot(ax, d.Axis, mu, 'Color', color, 'LineWidth', 1.6, ...
            'DisplayName', names(k) + " (n = " + count(k) + ")"); %#ok<AGROW>
        labels(end+1, 1) = lines(end).DisplayName; %#ok<AGROW>
    end
    data = table(groups(:), count, meanSpectra, sdSpectra, ...
        'VariableNames', {'Group', 'N', 'Mean', 'SD'});
end
