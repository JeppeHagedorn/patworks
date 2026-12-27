function h = transfer(primary, secondary, transferred, options)
    %transfer - Plot how transfer standards differ between two instruments
    %   H = patworks.plot.transfer(PRIMARY,SECONDARY) answers "how different
    %   are the same samples on the two instruments, and where along the
    %   axis?". PRIMARY and SECONDARY are SpectralData of the transfer
    %   standards measured on each instrument. Rows are paired by SampleID
    %   when both sets carry the same IDs, otherwise by row order. One axes
    %   shows the mean difference (secondary minus primary) with a +/- 1 SD
    %   band and a grey dotted zero line.
    %
    %   H = patworks.plot.transfer(PRIMARY,SECONDARY,TRANSFERRED) adds the
    %   mean difference after transfer (TRANSFERRED minus PRIMARY), where
    %   TRANSFERRED is SECONDARY mapped by a transfer model (for example
    %   DirectStandardization or PiecewiseDirectStandardization). The card
    %   reports the RMS difference before and after and the reduction.
    %
    %   View="spectra" draws the paired spectra themselves instead.
    %
    %   Options:
    %       View    - "difference" (default) or "spectra"
    %       Names   - names of the two instruments (default
    %                 ["primary" "secondary"])
    %       YLabel  - signal label (default D.Info.SignalLabel or Signal,
    %                 "Intensity" on a Raman axis, else "Signal")
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per difference line (Series, N, Mean, SD, RMS)
    %   or, with View="spectra", one row per spectrum (Instrument,
    %   SampleID). H.Info holds RMSBefore, RMSAfter, Reduction and Pairing.
    %
    %   Example:
    %       d = patworks.datasets.load("tablets");
    %       standards = d.role("transfer");
    %       patworks.plot.transfer(standards.where("Instrument", 1), ...
    %           standards.where("Instrument", 2), Names=["instrument 1" "instrument 2"]);
    %
    %   See also patworks.adaptation.DirectStandardization,
    %       patworks.adaptation.PiecewiseDirectStandardization, patworks.plot.spectra
    arguments
        primary
        secondary
        transferred = []
        options.View (1,1) string {mustBeMember(options.View, ["difference","spectra"])} = "difference"
        options.Names (1,2) string = ["primary" "secondary"]
        options.YLabel (1,1) string = missing
        options.Title (1,1) string = missing
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    a = patworks.plot.internal.asData(primary);
    [b, pairing, order] = paired(a, patworks.plot.internal.asData(secondary), "SECONDARY");
    hasAfter = ~isempty(transferred);
    if hasAfter
        [c, pairingAfter] = paired(a, patworks.plot.internal.asData(transferred), "TRANSFERRED");
        if pairing == "SampleID" && pairingAfter == "row order"
            % TRANSFERRED without matching IDs (a matrix) is SECONDARY
            % mapped row by row: it follows the pairing of SECONDARY.
            c = c.rows(order);
        end
    end
    x = a.Axis;
    names = options.Names;

    before = b.X - a.X;
    rmsBefore = sqrt(mean(before.^2, 'all'));
    rmsAfter = NaN;
    if hasAfter
        after = c.X - a.X;
        rmsAfter = sqrt(mean(after.^2, 'all'));
    end

    signal = patworks.plot.internal.signalLabel(a, options.YLabel);

    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "spectral", options.Visible);
    S = patworks.plotting.Style;
    tab10 = patworks.plotting.internal.colorMap('tab10');
    graphics = struct();
    n = a.NumSamples;
    if options.View == "difference"
        graphics.Zero = yline(ax, 0, ':', 'Color', S.ZeroLineColor, 'HandleVisibility', 'off');
        series = names(2) + " − " + names(1);
        [graphics.Bands, graphics.Lines] = differenceLine(ax, x, before, tab10(2, :), ...
            "Before transfer (" + series + ")");
        seriesNames = "before"; meanRows = mean(before, 1); sdRows = sdOf(before); rmsRows = rmsBefore;
        if hasAfter
            [band2, line2] = differenceLine(ax, x, after, tab10(1, :), ...
                "After transfer (transferred − " + names(1) + ")");
            graphics.Bands(end+1, 1) = band2;
            graphics.Lines(end+1, 1) = line2;
            seriesNames(2, 1) = "after";
            meanRows(2, :) = mean(after, 1);
            sdRows(2, :) = sdOf(after);
            rmsRows(2, 1) = rmsAfter;
        end
        data = table(seriesNames, repmat(n, numel(seriesNames), 1), meanRows, sdRows, rmsRows, ...
            'VariableNames', {'Series','N','Mean','SD','RMS'});
        yText = signal + " difference";
        titleText = "Instrument difference";
        handles = graphics.Lines;
    else
        handles = gobjects(0, 1);
        sets = {a, b};
        labels = names;
        colors = tab10(1:2, :);
        if hasAfter
            sets{3} = c;
            labels(3) = "transferred";
            colors(3, :) = tab10(3, :);
        end
        graphics.Lines = cell(numel(sets), 1);
        instrument = strings(0, 1); ids = strings(0, 1);
        for k = 1:numel(sets)
            lines = plot(ax, x, sets{k}.X.', '-', 'Color', [colors(k, :) 0.55], 'LineWidth', 0.9);
            set(lines(2:end), 'HandleVisibility', 'off');
            lines(1).DisplayName = labels(k);
            graphics.Lines{k} = lines;
            handles(end+1, 1) = lines(1); %#ok<AGROW>
            instrument = [instrument; repmat(labels(k), n, 1)]; %#ok<AGROW>
            ids = [ids; string(a.SampleID)]; %#ok<AGROW>
        end
        data = table(instrument, ids, 'VariableNames', {'Instrument','SampleID'});
        yText = signal;
        titleText = "Transfer standards";
    end
    ax.XLimitMethod = 'tight';
    graphics.Legend = [];
    if numel(handles) > 1
        graphics.Legend = patworks.plotting.internal.enableInteractiveLegend(ax, handles, ...
            get(handles, 'DisplayName'), 'Location', patworks.plotting.internal.chooseCorner(ax));
    end

    card = "RMS difference " + patworks.plot.internal.formatValue(rmsBefore);
    reduction = NaN;
    if hasAfter
        card = "RMS difference before " + patworks.plot.internal.formatValue(rmsBefore);
        reduction = 100 * (1 - rmsAfter / rmsBefore);
        card = card + "  ·  after " + patworks.plot.internal.formatValue(rmsAfter);
        card(2, 1) = "Reduction " + patworks.plot.internal.formatValue(reduction) + " %";
    end
    graphics.Metrics = patworks.plot.internal.card(ax, card);

    if ~ismissing(options.Title)
        titleText = options.Title;
    end
    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        subtitleText = sprintf("%d paired standards (by %s)", n, pairing);
        if strlength(a.Name) > 0
            subtitleText = a.Name + "  ·  " + subtitleText;
        end
        if options.View == "difference" && n > 1
            subtitleText = subtitleText + "  ·  band ± 1 SD";
        end
    end
    patworks.plot.internal.finish(ax, titleText, subtitleText, a.axisLabel(), yText);
    info = struct('RMSBefore', rmsBefore, 'RMSAfter', rmsAfter, 'Reduction', reduction, ...
        'NumPairs', n, 'Pairing', pairing, 'View', options.View);
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end

function [b, pairing, order] = paired(a, b, name)
    order = (1:b.NumSamples).';
    if b.NumVariables ~= a.NumVariables
        error('patworks:plot:TransferShape', '%s has %d variables; PRIMARY has %d.', ...
            name, b.NumVariables, a.NumVariables);
    end
    idsA = string(a.SampleID);
    idsB = string(b.SampleID);
    if numel(unique(idsA)) == numel(idsA) && numel(idsA) == numel(idsB) && ...
            all(ismember(idsA, idsB)) && all(ismember(idsB, idsA))
        [~, order] = ismember(idsA, idsB);
        b = b.rows(order);
        pairing = "SampleID";
    elseif b.NumSamples == a.NumSamples
        pairing = "row order";
    else
        error('patworks:plot:TransferPairs', ...
            '%s has %d spectra; PRIMARY has %d and the SampleIDs do not match.', ...
            name, b.NumSamples, a.NumSamples);
    end
end

function [bandHandle, lineHandle] = differenceLine(ax, x, D, color, name)
    mu = mean(D, 1);
    sd = sdOf(D);
    bandHandle = fill(ax, [x, fliplr(x)], [mu + sd, fliplr(mu - sd)], color, ...
        'FaceAlpha', 0.15, 'EdgeColor', 'none', 'HandleVisibility', 'off');
    lineHandle = plot(ax, x, mu, '-', 'Color', color, 'LineWidth', 1.5, 'DisplayName', name);
end

function sd = sdOf(D)
    if size(D, 1) > 1
        sd = std(D, 0, 1);
    else
        sd = zeros(1, size(D, 2));
    end
end
