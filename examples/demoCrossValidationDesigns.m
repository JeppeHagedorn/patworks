function result = demoCrossValidationDesigns(options)
    %demoCrossValidationDesigns - Compare grouped blinds and forward CV
    %   RESULT = demoCrossValidationDesigns shows two designs on the same
    %   24 generated scans. RESULT.CV and RESULT.ForwardCV keep each
    %   design's predictions and coverage. Specimens have unequal repeats.
    %
    %   The demo pauses interactively and narrates in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   CreateFigures=false returns results without opening graphics.
    %
    %   See also patworks.modelSelection.makeSplits, patworks.plot.splits,
    %       patworks.plot.cvSchemes
    arguments
        options.Visible {mustBeTextScalar,mustBeMember(options.Visible,["on","off"])} = demoSupport.defaultVisibility()
        options.CreateFigures (1,1) logical = true
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    interactive = demoSupport.showSteps(options.PauseBetweenSteps);
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Choose the independent unit", ...
        "The data have 24 scans from 12 specimens. Split whole specimens.");
    % @demo 1
    specimen = repelem((1:12)',repmat([1;3],6,1));
    material = repelem(["A";"B";"C"],8);
    reading = (1:numel(specimen))';
    % @end
    % Generate each spectrum from a concentration band and a matrix band.
    % All readings of a specimen share its reference concentration.
    % @demo 1
    levels = [1.1; 3.2; 2.0; 4.1; 2.6; 1.3; 3.8; 2.2; 3.0; 4.3; 1.7; 2.8];
    y = levels(specimen);
    % @end
    wavelength = linspace(1000,1600,48);
    analyteBand = exp(-((wavelength-1260)/55).^2);
    matrixBand = exp(-((wavelength-1430)/75).^2);
    X = y*analyteBand + (1+0.3*cos(specimen))*matrixBand ...
        + 0.015*sin(reading+wavelength/45);
    template = patworks.regression.PLS(NumComponents=2);
    scans = patworks.SpectralData(X, Axis=wavelength, AxisName="Wavelength", AxisUnits="nm", ...
        Y=y, ResponseNames="Analyte", ResponseUnits="a.u.", Name="synthetic", ...
        Samples=table(compose("S%02d",specimen),material,'VariableNames',{'Specimen','Material'}));

    demoSupport.observe(options.PauseBetweenSteps, ...
        table(reading(1:8),specimen(1:8),material(1:8),VariableNames=["Scan","Specimen","Material"]));
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Test across the represented materials", ...
        "Class-wise blinds distribute whole specimens across three folds.");
    % @demo 2
    locked = zeros(size(reading));
    locked(1) = 3;
    blinds = patworks.modelSelection.makeSplits(numel(y),Method="venetian", ...
        NumFolds=3,Labels=material,Groups=specimen,FoldIDs=locked);
    cv = patworks.modelSelection.crossValidate(template,X,y,Splits=blinds, ...
        Groups=specimen,Scoring="rmse",Aggregation="pooled");
    % @end
    if interactive
        fprintf("Blinds test %d scans with pooled RMSE %.4g.\n",nnz(cv.TestCounts),cv.PooledScore);
    end

    demoSupport.observe(options.PauseBetweenSteps, ...
        table(nnz(cv.TestCounts),cv.PooledScore,VariableNames=["BlindsTestScans","BlindsPooledRMSE"]));
    if options.CreateFigures
        % @demo 2
        blindsPlot = patworks.plot.splits(blinds, scans, GroupBy="Specimen", ...
            Title="Class-wise venetian blinds over whole specimens", Visible=options.Visible);
        % @end
        demoSupport.observe(options.PauseBetweenSteps,blindsPlot.Figure);
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Test only on later specimens", ...
        "Earlier specimens train the model. A one-specimen gap separates each test window.");
    % @demo 3
    forward = patworks.modelSelection.makeSplits(numel(y),Method="group-time", ...
        Groups=specimen,NumFolds=3,InitialTrainSize=5,TestSize=2,Gap=1);
    forwardCV = patworks.modelSelection.crossValidate(template,X,y,Splits=forward, ...
        Groups=specimen,Scoring="rmse",Aggregation="pooled");
    % @end
    if interactive
        fprintf("Forward windows test %d scans with pooled RMSE %.4g.\n", ...
            nnz(forwardCV.TestCounts),forwardCV.PooledScore);
        fprintf("Choose the split for the intended use. The two scores cover different specimens.\n");
    end

    figures = [];
    if options.CreateFigures
        % @demo 3
        forwardPlot = patworks.plot.splits(forward, scans, GroupBy="Specimen", ...
            Title="Forward windows with a one-specimen gap", Visible=options.Visible);
        designs = patworks.plot.cvSchemes(scans, struct('Blinds', blinds, 'Forward', forward), ...
            GroupBy="Specimen", Title="Which fold tests each scan in the two designs", ...
            Visible=options.Visible);
        % @end
        figures = [blindsPlot.Figure forwardPlot.Figure designs.Figure];
    end
    shared = arrayfun(@(s)numel(intersect(specimen(s.TrainIndices),specimen(s.TestIndices))),blinds);
    metrics = struct('PhysicalSpecimens',numel(unique(specimen)), ...
        'SharedGroups',sum(shared),'MeanFoldRMSE',cv.MeanScore, ...
        'PooledRMSE',cv.PooledScore,'TestedRows',nnz(cv.TestCounts), ...
        'ForwardRMSE',forwardCV.PooledScore,'ForwardTestedRows',nnz(forwardCV.TestCounts));
    result = demoSupport.result(mfilename,figures,metrics, ...
        'Class-wise blinds and forward testing represent different prediction tasks.');
    result.BlindsSplits = blinds;
    result.CV = cv;
    result.ForwardCV = forwardCV;
    result.ForwardSplits = forward;
    result.Specimen = specimen;
    result.Material = material;
end
