function [fig,details] = plotSpectralRegistration(fitted,spectrum,options)
    %plotSpectralRegistration - Show how one spectrum is aligned to the reference peaks
    %   Lower-level drawing function; patworks.plot has no registration view.
    %   [FIG, D] = patworks.plotting.plotSpectralRegistration(FITTED, X,
    %   Metadata=M) overlays the reference, the observed spectrum X and the
    %   aligned spectrum for a fitted PiecewiseSpectralRegistration, and
    %   shows the shift found at each anchor peak (unresolved anchors keep
    %   their status).
    %
    %   Inputs:
    %       FITTED - fitted patworks.adaptation.PiecewiseSpectralRegistration
    %       X      - one spectrum (row vector)
    %
    %   Options:
    %       Metadata - struct with XAxis and XAxisUnits of X (required by the
    %                  registration)
    %       Visible  - "on" (default) or "off"
    %
    %   Result:
    %       D - registration details of X (matched positions, shifts, status)
    %
    %   Example:
    %       x = 1000:2:1400; peak = @(c) exp(-((x - c)/8).^2);
    %       meta = struct('XAxis', x, 'XAxisUnits', "cm^-1");
    %       reg = fit(patworks.adaptation.PiecewiseSpectralRegistration(AnchorWindows=[1080 1120; 1280 1320], MaxShift=10), peak(1100) + peak(1300), Metadata=meta);
    %       [fig, D] = patworks.plotting.plotSpectralRegistration(reg, peak(1104) + peak(1296), Metadata=meta, Visible="off");
    %
    %   See also patworks.adaptation.PiecewiseSpectralRegistration, patworks.adaptation.SpectralRegistration
    arguments
        fitted (1,1) patworks.adaptation.PiecewiseSpectralRegistration
        spectrum (1,:) double {mustBeReal,mustBeFinite,mustBeNonempty}
        options.Metadata (1,1) struct = struct()
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    [aligned,details] = fitted.register(spectrum,Metadata=options.Metadata);
    S = patworks.plotting.Style;
    palette = patworks.plotting.internal.colorMap('tab10');
    fig = figure('Name','Spectral registration','NumberTitle','off', ...
        'Visible',options.Visible,'Color','white', ...
        'DefaultAxesColorOrder',palette, ...
        'Colormap',patworks.plotting.internal.colorMap('viridis'));
    patworks.plotting.internal.lightFigure(fig);
    fig.Position(3:4) = [980 580];
    layout = tiledlayout(fig,2,1,'TileSpacing','compact','Padding','compact');
    spectral = nexttile(layout);
    patworks.plotting.internal.styleAxes(spectral,Mode="spectral",Compact=true);
    hold(spectral,'on');
    hRef = plot(spectral,fitted.InputAxis,fitted.ReferenceSpectrum, ...
        'LineWidth',S.LineWidth,'DisplayName','Fitted reference');
    raw = plot(spectral,fitted.InputAxis,spectrum, ...
        'LineWidth',S.LineWidth,'DisplayName','Observed');
    patworks.plotting.internal.attachDataTips(hRef,{'Spectrum',"Fitted reference"}, ...
        XLabel="Coordinate ("+fitted.AxisUnits+")",YLabel='Intensity');
    patworks.plotting.internal.attachDataTips(raw,{'Spectrum',"Observed"}, ...
        XLabel="Coordinate ("+fitted.AxisUnits+")",YLabel='Intensity');
    if details.ValidRows
        hAlign = plot(spectral,fitted.OutputAxis,aligned, ...
            'LineWidth',S.LineWidth,'DisplayName','Aligned');
        patworks.plotting.internal.attachDataTips(hAlign,{'Spectrum',"Aligned"}, ...
            XLabel="Coordinate ("+fitted.AxisUnits+")",YLabel='Intensity');
    end
    for k = 1:numel(fitted.AnchorNames)
        locations = details.CandidatePositions{k};
        plot(spectral,locations,interp1(fitted.InputAxis,spectrum,locations,'linear'), ...
            'o','Color','white','MarkerFaceColor',raw.Color,'MarkerSize',6.5,'HandleVisibility','off');
        xline(spectral,fitted.ReferencePositions(k),':', ...
            'Color',patworks.plotting.internal.colorRgb(S.ZeroLineColor),'HandleVisibility','off');
    end
    title(spectral,'Spectra and Anchor Peak Candidates','FontName',S.FontName,'FontWeight','bold');
    ylabel(spectral,'Intensity','FontName',S.FontName);
    patworks.plotting.internal.enableInteractiveLegend(spectral,'Location','best');

    shift = nexttile(layout);
    patworks.plotting.internal.styleAxes(shift,Mode="scatter",Compact=true);
    hold(shift,'on');
    yline(shift,0,':','Color',patworks.plotting.internal.colorRgb(S.ZeroLineColor),'HandleVisibility','off');
    yline(shift,fitted.MaxShift,'--','Color',palette(4,:),'LineWidth',1.3,'DisplayName','±MaxShift');
    yline(shift,-fitted.MaxShift,'--','Color',palette(4,:),'LineWidth',1.3,'HandleVisibility','off');
    hShift = plot(shift,fitted.ReferencePositions,details.Displacements,'o-', ...
        'Color',palette(1,:),'MarkerFaceColor',palette(1,:),'MarkerEdgeColor','white', ...
        'LineWidth',S.LineWidth,'MarkerSize',7,'DisplayName','Measured shift');
    patworks.plotting.internal.attachDataTips(hShift, ...
        {'Anchor',fitted.AnchorNames(:);'Status',details.AnchorStatus(:)}, ...
        XLabel="Reference ("+fitted.AxisUnits+")",YLabel="Shift ("+fitted.AxisUnits+")");
    ylim(shift,1.35*[-fitted.MaxShift fitted.MaxShift]);
    xticks(shift,fitted.ReferencePositions);
    xticklabels(shift,fitted.AnchorNames + " (" + compose("%.6g",fitted.ReferencePositions) + ")");
    shift.TickLabelInterpreter = 'none';
    for k = find(details.AnchorStatus~="matched")
        text(shift,fitted.ReferencePositions(k),0,details.AnchorStatus(k), ...
            'FontName',S.FontName,'FontSize',S.AnnotationFontSize, ...
            'HorizontalAlignment','center','VerticalAlignment','bottom','Interpreter','none');
    end
    xlabel(spectral,"Spectral coordinate ("+fitted.AxisUnits+")",'FontName',S.FontName);
    xlabel(shift,"Reference anchors ("+fitted.AxisUnits+")",'FontName',S.FontName);
    ylabel(shift,"Displacement ("+fitted.AxisUnits+")",'FontName',S.FontName);
    title(shift,'Observed Peak Position Minus Reference Position','FontName',S.FontName,'FontWeight','bold');
    linkaxes([spectral shift],'x');
    xlim(spectral,[min(fitted.InputAxis),max(fitted.InputAxis)]);
    if fitted.InputAxis(1)>fitted.InputAxis(end)
        spectral.XDir = 'reverse';
        shift.XDir = 'reverse';
    end
end
