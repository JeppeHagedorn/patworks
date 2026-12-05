function [fig,details] = plotSpectralRegistration(fitted,spectrum,options)
    %plotSpectralRegistration - Inspect fitted anchor matches for one spectrum
    %   FIG = plotSpectralRegistration(FITTED,X,Metadata=M) overlays the
    %   reference, observed and aligned spectrum and shows the local
    %   physical displacements. Unresolved anchors retain their status.
    %
    %   [FIG,D] = plotSpectralRegistration(...,Visible="off") also returns
    %   the registration diagnostics for the supplied spectrum.
    %
    %   See also patworks.adaptation.PiecewiseSpectralRegistration
    arguments
        fitted (1,1) patworks.adaptation.PiecewiseSpectralRegistration
        spectrum (1,:) double {mustBeReal,mustBeFinite,mustBeNonempty}
        options.Metadata (1,1) struct = struct()
        options.Visible (1,1) string {mustBeMember(options.Visible,["on","off"])} = "on"
    end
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
