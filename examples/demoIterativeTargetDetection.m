function output = demoIterativeTargetDetection(options)
    %demoIterativeTargetDetection - Screen a generated reflectance image
    %   R = demoIterativeTargetDetection fits two overlapping synthetic
    %   reference spectra together against an image-specific background.
    %   Some pixels contain both references. A third material is present
    %   in the image and omitted from the reference library.
    %
    %   R = demoIterativeTargetDetection(Visible="off") creates hidden
    %   figures. R.Metrics compares the detection decisions against the
    %   known mixture fractions. Each mixed pixel counts once per target.
    %   Blanks contain only background. The labels and fractions are used
    %   for evaluation after the detector has screened the complete image.
    %   R.NewAcquisition scores a second simulated acquisition with
    %   independently generated measurement noise and the fitted detector.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.detection.iterativeTargetDetection,
    %       patworks.plotting.plotTargetDetection, runDemos
    arguments
        options.Visible {mustBeTextScalar,mustBeMember(options.Visible,["on","off"])} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Screen a generated reflectance image", ...
        "Compare the reference A and B spectra where their bands differ. Where might a mixture or an unlisted absorber make identification ambiguous?");
    % @demo 1
    [cube,wavelength,library,spectra,fractions] = makeImage(1591);
    names = ["Reference A","Reference B"];
    references = patworks.SpectralData(library,Axis=wavelength,AxisName="Wavelength",AxisUnits="nm", ...
        SampleID=names');
    inputPlot = patworks.plot.spectra(references,ColorBy="SampleID",YLabel="Reflectance", ...
        Title="The two reference signatures used by the detector",Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,inputPlot.Figure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Fit the target detector", ...
        "Use the known target library and keep the detector state for the second acquisition.");
    % @demo 2
    result = patworks.detection.iterativeTargetDetection(cube,library, ...
        TargetNames=names,ClutterComponents=1,XAxis=wavelength,XAxisUnits="nm");
    freshCube = makeImage(2791);
    newAcquisition = patworks.detection.applyTargetDetection(result.Model,freshCube, ...
        XAxis=wavelength,XAxisUnits="nm");
    % @end

    planted = reshape(fractions,[],3)>0;
    blank = ~any(planted,2);
    mixed = all(planted(:,1:2),2);
    detected = result.Classifications=="detected";
    noCall = result.PixelClass=="no-call";
    metrics = struct('TargetNames',names,'Pixels',size(planted,1), ...
        'PlantedPositives',sum(planted(:,1:2),1), ...
        'DetectedPositives',sum(detected & planted(:,1:2),1), ...
        'MixedPixels',nnz(mixed),'BothDetectedMixedPixels',nnz(mixed & all(detected,2)), ...
        'BlankPixels',nnz(blank),'BlankFalseDetections',nnz(blank & any(detected,2)), ...
        'BlankNoCalls',nnz(blank & noCall),'UnknownPixels',nnz(planted(:,3)), ...
        'UnknownNoCalls',nnz(planted(:,3) & noCall), ...
        'UnknownFalseDetections',nnz(planted(:,3) & any(detected,2)), ...
        'NewAcquisitionDetectedPositives',sum(newAcquisition.Classifications=="detected" & planted(:,1:2),1), ...
        'NewAcquisitionBlankFalseDetections',nnz(blank & newAcquisition.PixelClass=="detected"), ...
        'NewAcquisitionBlankNoCalls',nnz(blank & newAcquisition.PixelClass=="no-call"));

    demoSupport.observe(options.PauseBetweenSteps, ...
        table(names(:),sum(detected,1).',VariableNames=["Target","PixelsCalledDetected"]));
    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Reveal truth, detections and no-calls", ...
        "Compare target maps with the planted masks, then check how the fitted detector scores an independent acquisition.");
    % @demo 3
    materials = patworks.SpectralData(spectra,Axis=wavelength,AxisName="Wavelength",AxisUnits="nm", ...
        SampleID=["Background";names';"Unlisted material"]);
    materialPlot = patworks.plot.spectra(materials,ColorBy="SampleID",YLabel="Reflectance", ...
        Title="All materials in the image, including the unlisted one",Visible=options.Visible);
    figureA = patworks.plotting.plotTargetDetection(result,Target=1,Visible=options.Visible);
    figureB = patworks.plotting.plotTargetDetection(result,Target=2,Visible=options.Visible);
    % @end
    truthFigure = plotPlantedFractions(fractions,[names,"Unlisted material"],options.Visible);
    output = demoSupport.result('demoIterativeTargetDetection', ...
        [truthFigure figureA figureB materialPlot.Figure],metrics, ...
        'Joint screening of two synthetic materials against known pixel mixtures.');
    output.Figures = [output.Figures inputPlot.Figure];
    output.NewAcquisition = newAcquisition;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(output.Metrics);
    end
end

function fig = plotPlantedFractions(fractions,labels,visible)
    % The planted truth is three images side by side on one colour scale;
    % no patworks.plot function draws image maps, so draw them directly.
    fig = demoSupport.newFigure('Planted material fractions',Visible=visible);
    layout = tiledlayout(fig,1,3,TileSpacing="compact",Padding="compact");
    title(layout,'Planted material fractions','FontWeight','bold');
    for material = 1:3
        ax = nexttile(layout);
        imagesc(ax,fractions(:,:,material),[0 0.6]);
        axis(ax,'image');
        title(ax,labels(material),'FontWeight','normal');
        xlabel(ax,'Pixel column');
        ylabel(ax,'Pixel row');
    end
    scale = colorbar(ax);
    scale.Label.String = 'Planted fraction';
end

function [cube,wavelength,library,spectra,fractions] = makeImage(seed)
    wavelength = linspace(1000,1800,54);
    peak = @(center,width) exp(-0.5*((wavelength-center)/width).^2);
    background = 0.66 - 0.07*peak(1430,67);
    shared = 0.65 - 0.18*peak(1250,54);
    library = [shared-0.17*peak(1510,42); shared-0.16*peak(1590,48)];
    unknown = 0.64 - 0.31*peak(1700,37);
    spectra = [background;library;unknown];

    [row,col] = ndgrid(1:26,1:40);
    spot = @(r,c,ry,rx) max(0,1-((row-r)/ry).^2-((col-c)/rx).^2);
    fractions = cat(3,0.53*spot(13,15,4.1,5.4), ...
        0.49*spot(15,19,4.1,5.4),0.51*spot(6,32,2.5,3.1));
    weights = reshape(fractions,[],3);
    rows = (1-sum(weights,2))*background + weights*spectra(2:end,:);
    stream = RandStream('mt19937ar',Seed=seed);
    illumination = 0.91 + 0.16*rand(stream,numel(row),1);
    rows = illumination.*rows + 0.003*randn(stream,size(rows));
    cube = reshape(rows,size(row,1),size(row,2),[]);
end
