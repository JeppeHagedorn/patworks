function [fig, panels] = plotTargetDetection(result, options)
    %plotTargetDetection - Plot target scores, decisions and residuals of a detection
    %   Lower-level drawing function; patworks.plot has no target-detection
    %   view. [FIG, PANELS] = patworks.plotting.plotTargetDetection(R) draws,
    %   for one target of an iterativeTargetDetection or applyTargetDetection
    %   result, the standardised score, the decision class and the Q residual:
    %   as maps for an image cube (excluded pixels stay blank), or against
    %   the row number for a spectra matrix.
    %
    %   Options:
    %       Target  - target column (default 1)
    %       Visible - "on" (default) or "off"
    %
    %   Result:
    %       PANELS - the score, decision and residual axes
    %
    %   Example:
    %       s = RandStream("mt19937ar", "Seed", 1);
    %       bands = linspace(0, 1, 40); target = exp(-((bands - 0.5)/0.05).^2) + 0.2;
    %       cube = repmat(reshape(1 + 0.3*bands, 1, 1, []), 12, 12) .* (1 + 0.02*randn(s, 12, 12, 40));
    %       cube(3:5, 3:5, :) = cube(3:5, 3:5, :) + 0.5*reshape(target, 1, 1, []);
    %       r = patworks.detection.iterativeTargetDetection(cube, target);
    %       [fig, panels] = patworks.plotting.plotTargetDetection(r, Visible="off");
    %
    %   See also patworks.detection.iterativeTargetDetection, patworks.detection.applyTargetDetection
    arguments
        result (1,1) struct
        options.Target (1,1) {mustBeNumeric,mustBeInteger,mustBePositive,mustBeFinite} = 1
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    required = ["Scores","Classifications","TargetNames","QResiduals","QLimit","ImageSize"];
    if ~all(isfield(result,required))
        error('patworks:plotting:PlotResult','Supply a result from iterativeTargetDetection or applyTargetDetection.');
    end
    [count, targets] = size(result.Scores);
    if ~isnumeric(result.Scores) || ~isreal(result.Scores) || ~ismatrix(result.Scores) || ...
            isempty(result.Scores) || ~isequal(size(result.Classifications),[count targets]) || ...
            numel(result.TargetNames) ~= targets || ~isnumeric(result.QResiduals) || ...
            ~isreal(result.QResiduals) || ~isequal(size(result.QResiduals),[count 1]) || ...
            ~isnumeric(result.QLimit) || ~isreal(result.QLimit) || ~isscalar(result.QLimit)
        error('patworks:plotting:PlotResult','Check score, classification, target and residual dimensions.');
    end
    if options.Target > targets
        error('patworks:plotting:PlotTarget','Target must identify one column of Scores.');
    end
    imageSize = result.ImageSize;
    if ~isempty(imageSize) && ~(isnumeric(imageSize) && isreal(imageSize) && ...
            numel(imageSize)==2 && all(isfinite(imageSize) & imageSize>=1 & ...
            imageSize==fix(imageSize),'all') && prod(double(imageSize))==count)
        error('patworks:plotting:PlotImageSize','ImageSize must match the number of spectral rows.');
    end
    labels = ["clutter","possible","detected","no-call","excluded"];
    [recognized,codes] = ismember(string(result.Classifications(:,options.Target)),labels);
    if ~all(recognized)
        error('patworks:plotting:PlotClass','A target classification is unrecognized.');
    end
    score = double(result.Scores(:,options.Target));
    residual = double(result.QResiduals);
    excluded = codes==5;
    score(excluded) = NaN;
    residual(excluded) = NaN;

    S = patworks.plotting.Style;
    palette = patworks.plotting.internal.colorMap('tab10');
    classColors = palette([1 2 3 5 8],:);
    continuous = patworks.plotting.internal.colorMap('viridis');
    fig = figure('Visible',options.Visible,'Name','Iterative target detection', ...
        'NumberTitle','off','Color','white', ...
        'DefaultAxesColorOrder',palette,'Colormap',continuous);
    patworks.plotting.internal.lightFigure(fig);
    if isempty(imageSize)
        fig.Position(3:4) = [960 660];
        layout = tiledlayout(fig,3,1,'TileSpacing','compact','Padding','compact');
    else
        fig.Position(3:4) = [1280 460];
        layout = tiledlayout(fig,1,3,'TileSpacing','compact','Padding','compact');
    end
    title(layout,string(result.TargetNames(options.Target)), ...
        'FontName',S.FontName,'FontSize',S.TitleFontSize,'FontWeight','bold','Interpreter','none');
    panels = gobjects(1,3);
    for panel = 1:3
        panels(panel) = nexttile(layout);
    end
    if isempty(imageSize)
        rows = (1:count).';
        for ax = panels
            patworks.plotting.internal.styleAxes(ax,Mode="spectral",Compact=true);
        end
        hScore = plot(panels(1),rows,score,'.','Color',palette(1,:),'MarkerSize',10);
        patworks.plotting.internal.attachDataTips(hScore, ...
            {'Classification',string(result.Classifications(:,options.Target))}, ...
            XLabel='Spectrum row',YLabel='Standardized score');
        ylabel(panels(1),'Standardized score','FontName',S.FontName);
        hDec = scatter(panels(2),rows,codes,26,classColors(codes,:),'filled', ...
            'MarkerEdgeColor','white','LineWidth',0.4);
        patworks.plotting.internal.attachDataTips(hDec, ...
            {'Decision',string(result.Classifications(:,options.Target)); ...
             'Score',score;'Q residual',residual}, ...
            XLabel='Spectrum row',YLabel='Code');
        ylim(panels(2),[0.5 5.5]);
        yticks(panels(2),1:5);
        yticklabels(panels(2),labels);
        ylabel(panels(2),'Decision','FontName',S.FontName);
        hRes = plot(panels(3),rows,residual,'.','Color',palette(1,:),'MarkerSize',10);
        patworks.plotting.internal.attachDataTips(hRes, ...
            {'Classification',string(result.Classifications(:,options.Target))}, ...
            XLabel='Spectrum row',YLabel='Q residual');
        hold(panels(3),'on');
        limitLine = gobjects(0);
        if isfinite(result.QLimit)
            limitLine = yline(panels(3),result.QLimit,'--','Q limit','Color',palette(4,:),'LineWidth',1.3);
        end
        patworks.plotting.internal.includeInLimits(panels(3),limitLine);
        ylabel(panels(3),'Q residual','FontName',S.FontName);
        xlabel(panels(3),'Spectrum row','FontName',S.FontName);
        linkaxes(panels,'x');
        xlim(panels(1),[0.5 count+0.5]);
    else
        imageSize = double(imageSize(:).');
        mapPanel(panels(1),reshape(score,imageSize),continuous,'Standardized target score');
        cb = mapPanel(panels(2),reshape(codes,imageSize),classColors,'Decision');
        clim(panels(2),[0.5 5.5]);
        cb.Ticks = 1:5;
        cb.TickLabels = labels;
        residualTitle = "Q residual";
        if isfinite(result.QLimit)
            residualTitle = compose("Q residual (limit %.3g)",result.QLimit);
        end
        mapPanel(panels(3),reshape(residual,imageSize),continuous,residualTitle);
        linkaxes(panels,'xy');
    end
end

function cb = mapPanel(ax,values,palette,label)
    S = patworks.plotting.Style;
    imagesc(ax,values,'AlphaData',double(isfinite(values)));
    axis(ax,'image');
    patworks.plotting.internal.styleAxes(ax,Mode="image",Compact=true);
    colormap(ax,palette);
    ax.Color = [0.94 0.95 0.96];
    cb = colorbar(ax);
    cb.FontName = S.FontName;
    cb.FontSize = S.ColorbarFontSize - 1;
    title(ax,label,'FontName',S.FontName,'FontWeight','bold');
    xlabel(ax,'Pixel column','FontName',S.FontName);
    ylabel(ax,'Pixel row','FontName',S.FontName);
end
