function output=demoFastHyperspectral(opts)
%demoFastHyperspectral - Compare line anomaly detection and chemical maps.
%   An independent clean scene supplies the anomaly threshold. A second
%   generated cube contains a known material and an unlisted inclusion.
%   The calibrated ITD is checked against whole-cube scoring. Reported speed
%   covers processing this in-memory cube on the current machine.
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    arguments
        opts.Visible (1,1) string {mustBeMember(opts.Visible,["on","off"])}=demoSupport.defaultVisibility()
        opts.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(opts.PauseBetweenSteps,1,"Compare line anomaly detection and chemical maps", ...
        "Compare the three planted signatures. A calibrated detector is given the known target only. Which signals could an anomaly detector still pick up?");
    stream=RandStream('mt19937ar','Seed',1600); bands=40; width=64; height=48;
    % @demo 1
    axis=linspace(0,1,bands);
    library=[.65+.16*cos(axis*4);.58+.75*exp(-((axis-.31)/.07).^2); ...
        .48+.82*exp(-((axis-.77)/.05).^2)];
    % @end
    [row,col]=ndgrid(1:height,1:width);
    known=row>=20 & row<=32 & col>=11 & col<=22;
    unknown=row>=27 & row<=37 & col>=45 & col<=54;
    blank=~(known|unknown);
    % @demo 1
    clean=makeScene(false(size(known)),false(size(unknown)));
    cube=makeScene(known,unknown);
    signatures=patworks.SpectralData(library,Axis=axis,AxisName="Relative spectral coordinate", ...
        SampleID=["Background";"Known target";"Unlisted inclusion"]);
    inputPlot=patworks.plot.spectra(signatures,ColorBy="SampleID",YLabel="Reflectance", ...
        Title="Planted spectral signatures in the simulated scene",Visible=opts.Visible);
    % @end
    demoSupport.observe(opts.PauseBetweenSteps,inputPlot.Figure);
    demoSupport.reviewStep(opts.PauseBetweenSteps,2,"Compare detection and unmixing maps", ...
        "Inspect where moving-background RX, calibrated target scoring, and endmember abundances respond to different material.");
    % @demo 2
    model=patworks.detection.StreamingRX(NumProjections=8,WarmupLines=8,Momentum=.08);
    calibration=model.score(clean); threshold=quantile(calibration(isfinite(calibration)),.995);
    ordinary=model.score(cube);
    model=patworks.detection.StreamingRX(NumProjections=8,WarmupLines=8,Momentum=.08,UpdateLimit=threshold);
    ticID=tic; rx=model.score(cube); elapsed=toc(ticID);
    target=patworks.detection.iterativeTargetDetection(clean,library(2,:),ClutterComponents=1);
    full=patworks.detection.applyTargetDetection(target,cube);
    tile=patworks.detection.scoreTargetTiles(target,cube,TileHeight=7);
    % @end
    u=patworks.detection.unmixSuccessiveProjection(cube,3);
    valid=isfinite(rx); alarm=rx>threshold;
    metrics=struct('LinesPerSecond',height/elapsed,'Bands',bands,'PixelsPerLine',width, ...
        'UnknownRecall',mean(alarm(unknown)),'UngatedUnknownRecall',mean(ordinary(unknown)>threshold), ...
        'BackgroundFalsePositiveRate',mean(alarm(blank&valid)), ...
        'TileDisagreements',nnz(tile.PixelClass(:)~=full.PixelClass),'RXThreshold',threshold, ...
        'MeanUnmixingResidual',mean(u.Residual,'all'));
    fig=demoSupport.newFigure('Line-scan hyperspectral analysis',Visible=opts.Visible);
    layout=tiledlayout(fig,1,3,'Padding','compact','TileSpacing','compact');
    title(layout,'Line-scan hyperspectral maps','FontWeight','bold');
    ax=nexttile(layout); imagesc(ax,double(known)+2*double(unknown)); axisImage(ax,'Planted (second patch unlisted)');
    ax=nexttile(layout); imagesc(ax,alarm); axisImage(ax,'Streaming RX alarms');
    ax=nexttile(layout); imagesc(ax,tile.Scores(:,:,1)); axisImage(ax,'Known-target score');
    scale=colorbar(ax); scale.Label.String='Target score';
    extracted=patworks.SpectralData(u.Endmembers,Axis=axis,AxisName="Relative spectral coordinate", ...
        SampleID=["Endmember 1";"Endmember 2";"Endmember 3"]);
    endmemberPlot=patworks.plot.spectra(extracted,ColorBy="SampleID",YLabel="Reflectance", ...
        Title="Three extracted pixel spectra",Subtitle="Successive projection unmixing of the scene",Visible=opts.Visible);
    output=demoSupport.result("demoFastHyperspectral",[fig endmemberPlot.Figure],metrics, ...
        "Compare the unlisted inclusion with the calibrated known-target map and the extracted pixel spectra.");
    output.Figures = [output.Figures inputPlot.Figure];
    function scene=makeScene(k,u)
        fractions=[1-k(:)-u(:),double(k(:)),double(u(:))];
        spectra=fractions*library+.008*randn(stream,height*width,bands);
        scene=reshape(spectra,height,width,bands);
    end
    if demoSupport.showSteps(opts.PauseBetweenSteps)
        disp(output.Metrics);
    end
end
function axisImage(ax,heading)
    axis(ax,'image'); title(ax,heading,'FontWeight','normal'); xlabel(ax,'Pixel'); ylabel(ax,'Acquisition line');
end
