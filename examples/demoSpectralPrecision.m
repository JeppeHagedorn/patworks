function result = demoSpectralPrecision(options)
    %demoSpectralPrecision - Decide between more scans and more preparations for a powder blend
    %   D = demoSpectralPrecision simulates a NIR repeatability study of
    %   three powder blends (8, 10 and 12 % w/w API) measured static (the
    %   probe rescans one spot of a filled cup) and moving (a rotating cup,
    %   so every scan views new powder), on two days with three cup fills
    %   (preparations) per blend and day and six scans per fill. A fixed
    %   SNV-PLS model, calibrated on separate samples, turns every scan into
    %   an API result. patworks.validation.assessSpectralPrecision then
    %   attributes the variation by wavelength, projects it to the reported
    %   result and plans scans and preparations against a 0.2 % w/w SD
    %   target. The lesson: packing (scatter) dominates the raw spectral
    %   variance, the model removes most of it, and the two presentations
    %   need opposite remedies. A last step shows a confounded design.
    %
    %   D.Study, D.Spectra and D.Model hold the inputs; D.Assessment the
    %   result. The demo pauses interactively and narrates in batch. Set
    %   PauseBetweenSteps=false to skip narration and pauses.
    %   CreateFigures=false returns results without opening graphics.
    %
    %   See also patworks.validation.assessSpectralPrecision,
    %       patworks.validation.plotSpectralPrecision,
    %       patworks.validation.assessMethodPerformance
    arguments
        options.Visible (1,1) string {mustBeMember(options.Visible,["on","off"])} = demoSupport.defaultVisibility()
        options.CreateFigures (1,1) logical = true
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    interactive = demoSupport.showSteps(options.PauseBetweenSteps);
    stream = RandStream('mt19937ar','Seed',2300);
    axis = linspace(1100,2300,200);
    api = exp(-((axis-1650)/35).^2)+0.6*exp(-((axis-2150)/50).^2);
    excipient = exp(-((axis-1450)/80).^2)+0.8*exp(-((axis-1930)/90).^2)+0.5*exp(-((axis-2270)/60).^2);
    water = exp(-((axis-1940)/40).^2);
    detector = 2e-3;   % AU per channel and scan

    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Lay out the replicate study", ...
        "Three blends, two presentations, two days, three cup fills per blend and day, six scans per fill.");
    % Physics per presentation: per-scan composition seen by the probe
    % (static rescans see the same powder), per-fill composition and the
    % per-scan change of packing as the cup rotates.
    scanComposition = [0.03 0.6];   % % w/w SD
    fillComposition = [0.30 0.10];  % % w/w SD
    scanGain = [0 0.01];            % relative SD
    dayEffect = 0.004*randn(stream,2,1);
    blends = ["B08";"B10";"B12"]; nominal = [8;10;12];
    presentations = ["static";"moving"];
    [scan,fill,day,blend] = ndgrid(1:6,1:3,1:2,1:3);
    n = numel(scan);
    X = zeros(0,numel(axis)); study = table();
    for c = 1:2
        key = findgroups(blend(:),day(:),fill(:));
        fillOffset = fillComposition(c)*randn(stream,max(key),1);
        gain = 1+0.02*randn(stream,max(key),1);
        baseline = 0.005*randn(stream,max(key),1);
        content = nominal(blend(:))+fillOffset(key)+scanComposition(c)*randn(stream,n,1);
        g = gain(key).*(1+scanGain(c)*randn(stream,n,1));
        Xc = g.*(content/100*api+(1-content/100)*excipient)+baseline(key)+dayEffect(day(:))*water+detector*randn(stream,n,numel(axis));
        % @demo 1
        rows = table(blends(blend(:)),presentations(c)+"-"+blends(blend(:))+"-D"+day(:)+"-F"+fill(:), ...
            "D"+day(:),repmat(presentations(c),n,1),VariableNames=["Material","Preparation","Day","Condition"]);
        % @end
        X = [X;Xc]; study = [study;rows]; %#ok<AGROW>
    end
    spectra = patworks.SpectralData(X,Axis=axis,AxisName="Wavelength",AxisUnits="nm",Samples=study);
    demoSupport.observe(options.PauseBetweenSteps,study([1 2 7 37],:));

    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Fix the measurement procedure", ...
        "Calibrate SNV-PLS on separate samples. The assessment predicts with it and never refits it.");
    reference = 6+8*rand(stream,40,1);
    calX = (1+0.03*randn(stream,40,1)).*(reference/100*api+(1-reference/100)*excipient)+ ...
        0.01*randn(stream,40,1)+0.004*randn(stream,40,1)*water+detector*randn(stream,40,numel(axis));
    calibration = patworks.SpectralData(calX,Axis=axis,AxisName="Wavelength",AxisUnits="nm", ...
        Y=reference,ResponseNames="API",ResponseUnits="% w/w");
    % @demo 2
    model = fit(patworks.Pipeline({patworks.preprocessing.SNV(),patworks.regression.PLS(NumComponents=3)}),calibration);
    % @end

    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Attribute the spectral variation", ...
        "Estimate scan, fill and day components at every wavelength, within blends only.");
    % @demo 3 4 5 6
    rr = patworks.validation.assessSpectralPrecision(spectra,Model=model,ResponseNames="API", ...
        ResponseUnits="% w/w",Units="AU",ScansPerResult=[1 2 4 8 16],PreparationsPerResult=[1 2 3], ...
        TargetSD=0.2,Cost=[3 0.1],Seed=2300);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,rr.Design.Counts);
    % @demo 3
    demoSupport.observe(options.PauseBetweenSteps,rr.Components(:,["Condition","Source","MeanVariance","Share"]));
    % @end
    if interactive
        fprintf(['Packing (Preparation) carries most of the raw spectral variance in both presentations; ', ...
            'the per-scan share is larger when the cup moves.\n']);
    end

    demoSupport.reviewStep(options.PauseBetweenSteps,4,"Translate it to the reported result", ...
        "The model removes scatter. What remains is composition: the powder each scan or fill samples.");
    % @demo 4
    demoSupport.observe(options.PauseBetweenSteps,rr.Response.Components(:,["Condition","Source","SD","Lower","Upper"]));
    demoSupport.observe(options.PauseBetweenSteps,rr.Response.Contrasts(:,["Baseline","Condition","Source","SignedDifference"]));
    % @end

    demoSupport.reviewStep(options.PauseBetweenSteps,5,"Plan scans and preparations", ...
        "Static: rescanning one spot hardly helps. Moving: every extra scan samples more powder.");
    % @demo 5
    demoSupport.observe(options.PauseBetweenSteps,rr.Recommendation(:,["Condition","SingleScanSD", ...
        "FloorSD","RequiredScans","SuggestedDesign","OptimalScansPerPreparation"]));
    % @end
    if interactive
        fprintf('%s: %s\n',rr.Recommendation.Condition(1),rr.Recommendation.Decision(1));
        fprintf('%s: %s\n',rr.Recommendation.Condition(2),rr.Recommendation.Decision(2));
    end

    demoSupport.reviewStep(options.PauseBetweenSteps,6,"Check the averaging assumption", ...
        "Means of consecutive blocks of m scans should vary like s2_scan/m. A ratio well above 1 means drift.");
    % @demo 6
    demoSupport.observe(options.PauseBetweenSteps,rr.Response.AveragingCheck);
    % @end

    demoSupport.reviewStep(options.PauseBetweenSteps,7,"Recognise a confounded design", ...
        "If each day had its own analyst, day and analyst cannot be separated; their sum still can.");
    static = study.Condition=="static";
    confounded = study(static,:);
    % @demo 7
    confounded.Analyst = "A"+confounded.Day;
    c = patworks.validation.assessSpectralPrecision(X(static,:),confounded,Axis=axis,Model=model,NumSimulations=0);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,c.Design.Sources);
    demoSupport.observe(options.PauseBetweenSteps,c.Design.Notes);

    f = [];
    if options.CreateFigures
        f = [patworks.validation.plotSpectralPrecision(rr,Condition="static",Visible=options.Visible), ...
            patworks.validation.plotSpectralPrecision(rr,Condition="moving",Visible=options.Visible)];
    end
    advice = rr.Recommendation;
    metrics = struct('StaticSingleScanSD',advice.SingleScanSD(1),'StaticFloorSD',advice.FloorSD(1), ...
        'MovingSingleScanSD',advice.SingleScanSD(2),'MovingFloorSD',advice.FloorSD(2), ...
        'MovingRequiredScans',advice.RequiredScans(2));
    result = demoSupport.result(mfilename,f,metrics, ...
        'Static presentation needs more cup fills; moving presentation needs more scans.');
    result.Study = study; result.Spectra = spectra; result.Model = model; result.Assessment = rr;
end
