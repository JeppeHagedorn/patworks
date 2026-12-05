function result=demoModelExpansion(options)
    %demoModelExpansion - Explore nuisance, mixture and qualification models
    %   RESULT = demoModelExpansion shows compact GLSW, signed-distance
    %   contributions, train-only imputation and explicitly unfolded PCA,
    %   native CLS/MCR and SIMCA, and compares ROBPCA/RSIMPLS with
    %   classical fits on controlled contamination.
    %
    %   RESULT = demoModelExpansion(Visible="off") hides the figures.
    %   All data are generated locally and every model is native.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoInnerRelations, patworks.inspector.modelContributions
    arguments
        options.Visible {mustBeTextScalar,mustBeMember(options.Visible,["on","off"])}=demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Explore nuisance, mixture and qualification models", ...
        "Use separate generated examples to illustrate nuisance, mixture, missing-data, and robust-model assumptions.");
    % @demo 1
    d=demoSupport.makeSpectra();
    inputFigure=demoSupport.plotInput(d.Axis,[d.Test.Clean(1,:);d.Test.Interference(1,:)], ...
        "A held-out scan with and without the simulated interferent","Wavelength (nm)","Intensity (a.u.)",options.Visible,["Clean","With interferent"]);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,inputFigure);

    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Inspect the fitted nuisance example", ...
        "Read how removing a nuisance direction affects residuals and wavelength diagnostics before exploring the other model families.");
    % @demo 2
    glsw=fit(patworks.preprocessing.GLSW(Alpha=.05), ...
        d.Cal.Interference,Metadata=struct('XExternal',d.External));
    clean=glsw.transform(d.Test.Clean);
    corrected=glsw.transform(d.Test.Interference);
    model=fit(patworks.regression.PLS(NumComponents=2,Scale=false), ...
        d.Cal.Noisy,d.Cal.y);
    unusual=d.Test.Noisy(1,:)+.4*exp(-((d.Axis-1450)/12).^2);
    % @end
    % The filter is fitted once and applied to the clean and the interfered scan.
    filtered=spectralData([clean(1,:);corrected(1,:)],d.Axis);
    filteredPlot=patworks.plot.spectra(filtered,ColorBy=["Filtered clean reference";"Filtered observed"], ...
        YLabel="Filtered intensity (a.u.)",Title="The same fitted GLSW filter applied to both", ...
        Visible=options.Visible);
    % Which wavelengths make the spiked scan unusual (Q) and extreme (T²)?
    calibration=spectralData(d.Cal.Noisy,d.Axis);
    anomaly=spectralData(unusual,d.Axis);
    qPlot=patworks.plot.contributions(model,anomaly,1,Calibration=calibration, ...
        Title="Variables driving the new residual peak",Visible=options.Visible);
    t2Plot=patworks.plot.contributions(model,anomaly,1,Statistic="t2",Calibration=calibration, ...
        Title="Variables carrying the score distance",Visible=options.Visible);
    figures=[filteredPlot.Figure,qPlot.Figure,t2Plot.Figure];
    metrics=struct('RawInterferenceRMSE',sqrt(mean((d.Test.Interference-d.Test.Clean).^2,'all')), ...
        'FilteredInterferenceRMSE',sqrt(mean((corrected-clean).^2,'all')), ...
        'RetainedNuisanceDirections',size(glsw.Basis,2), ...
        'AnomalousSampleQ',qPlot.Info.Total,'AnomalousSampleT2',t2Plot.Info.Total);
    demoSupport.observe(options.PauseBetweenSteps,qPlot.Figure);

    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Handle missing entries and repeated scans", ...
        "Which rows supplied the imputation model, and what structure is preserved when a tensor is unfolded?");
    % @demo 3
    [missingFigures,missingMetrics]=missingAndTensorDemo(d,options.Visible);
    % @end
    figures=[figures,missingFigures]; metrics.MissingAndTensor=missingMetrics;
    demoSupport.observe(options.PauseBetweenSteps,missingFigures(1));

    demoSupport.reviewStep(options.PauseBetweenSteps,4,"Separate mixtures and test class membership", ...
        "Compare predicted mixture fractions with known fractions, then examine the class membership decision.");
    % @demo 4
    [mixtureFigures,mixtureMetrics]=mixtureMembershipDemo(options.Visible);
    % @end
    figures=[figures,mixtureFigures]; metrics.MixturesAndMembership=mixtureMetrics; metrics.NativeEngine=true;
    demoSupport.observe(options.PauseBetweenSteps,mixtureFigures(end));

    demoSupport.reviewStep(options.PauseBetweenSteps,5,"Challenge the model with contaminated calibration rows", ...
        "Inspect the recovered subspace and the prediction error on the independently generated clean test set.");
    % @demo 5
    [robustFigures,robustMetrics]=robustContaminationDemo(options.Visible);
    % @end
    figures=[figures,robustFigures]; metrics.RobustModels=robustMetrics;
    result=demoSupport.result(mfilename,[figures,inputFigure],metrics, ...
        'Generated data illustrate conventions: filtering changes signal too; imputation learns training rows only; unfolding PCA is distinct from PARAFAC; fixed pure spectra identify mixtures. Attributed ROBPCA/RSIMPLS fits use fixed teaching settings, known contamination roles and independent clean regression test rows; these examples do not establish general deployment accuracy.');
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end

function [figures,metrics]=robustContaminationDemo(visible)
    % ROBPCA: 80 regular rows in a known 2-D subspace plus 14 rows pushed
    % along a third, known direction.
    stream=RandStream('mt19937ar','Seed',123);
    [basis,~]=qr(randn(stream,8));truth=basis(:,1:2);
    regular=randn(stream,80,2)*diag([3 1.5])*truth'+.015*randn(stream,80,8);
    contaminated=randn(stream,14,2)*truth'+35*basis(:,3)'+.02*randn(stream,14,8);
    X=[regular;contaminated];
    robustPCA=patworks.decomposition.RobustPCA(NumComponents=2,NumTrials=40,RandomState=23).fit(X);
    [~,~,ordinaryBasis]=svd(X-mean(X,1),'econ');ordinaryBasis=ordinaryBasis(:,1:2);
    robustSubspaceError=norm(robustPCA.XLoadings*robustPCA.XLoadings'-truth*truth','fro');
    ordinarySubspaceError=norm(ordinaryBasis*ordinaryBasis'-truth*truth','fro');

    % RSIMPLS: 14 calibration rows with grossly wrong responses; clean test rows.
    stream=RandStream('mt19937ar','Seed',92);
    Xgood=randn(stream,80,2);Ygood=2+Xgood*[3;-2]+.03*randn(stream,80,1);
    Xbad=8+randn(stream,14,2);Ybad=-100+2*randn(stream,14,1);
    Xcal=[Xgood;Xbad];Ycal=[Ygood;Ybad];
    Xtest=randn(stream,30,2);Ytest=2+Xtest*[3;-2];
    robustPLS=patworks.regression.RobustPLS(NumComponents=2,NumTrials=40,RandomState=23).fit(Xcal,Ycal);
    classical=patworks.regression.MLR().fit(Xcal,Ycal);
    predictedRobust=robustPLS.predict(Xtest);
    predictedOrdinary=classical.predict(Xtest);
    independentPrediction=Xtest*robustPLS.Coef'+robustPLS.Intercept;
    predictionAgreement=max(abs(predictedRobust-independentPrediction));
    assert(predictionAgreement<1e-10,'patworks:demos:RobustPrediction', ...
        'Fitted robust predictions must agree with original-unit coefficients.');

    % The known roles of the calibration rows, on the known directions.
    [roleFigure,ax]=patworks.plotting.setupFigure(FigSize=[6.4 6.0],Visible=visible,Mode="scatter");
    hold(ax,'on'); tab10=patworks.plotting.internal.colorMap('tab10');
    scatter(ax,regular*truth(:,1),regular*basis(:,3),25,tab10(1,:),'o','filled', ...
        'DisplayName','Regular observations');
    scatter(ax,contaminated*truth(:,1),contaminated*basis(:,3),40,tab10(2,:),'x', ...
        'DisplayName','Added contamination');
    patworks.plotting.internal.enableInteractiveLegend(legend(ax,'Location','best'));
    patworks.plot.internal.finish(ax,"Generated calibration roles are known", ...
        sprintf("Distance to the true projector: PCA %.3g  ·  ROBPCA %.3g",ordinarySubspaceError,robustSubspaceError), ...
        "Known signal direction","Known contamination direction");

    % Classical and robust regression side by side on the same clean test rows.
    test=patworks.SpectralData(Xtest,Y=Ytest,ResponseNames="Response",Name="clean test");
    comparison=demoSupport.newFigure('Classical and robust regression on clean test rows',Visible=visible);
    layout=tiledlayout(comparison,1,2,'TileSpacing','compact','Padding','compact');
    patworks.plot.predicted(classical,test,Names="test",Title="Classical least squares", ...
        Parent=nexttile(layout));
    patworks.plot.predicted(robustPLS,test,Names="test",Title="RSIMPLS",Parent=nexttile(layout));
    figures=[roleFigure,comparison];

    errors=[patworks.metrics.rmse(Ytest,predictedOrdinary),patworks.metrics.rmse(Ytest,predictedRobust)];
    metrics=struct('RegularCalibrationRows',80,'ContaminatedCalibrationRows',14, ...
        'IndependentTestRows',30,'NumTrials',40, ...
        'PCATrueSubspaceError',ordinarySubspaceError,'RobustPCATrueSubspaceError',robustSubspaceError, ...
        'ClassicalRegressionTestRMSE',errors(1),'RobustPLSTestRMSE',errors(2), ...
        'PredictionAlgebraMaxError',predictionAgreement, ...
        'RobustPCAExcludedContaminatedRows',nnz(~robustPCA.InlierMask(81:end)), ...
        'RobustPLSExcludedContaminatedRows',nnz(~robustPLS.TrainingWeights(81:end)));
end

function [figures,metrics]=missingAndTensorDemo(d,visible)
    % Hide one value per calibration row and one column of the test scans.
    calibration=d.Cal.Noisy; test=d.Test.Noisy;
    columns=round(linspace(40,size(calibration,2)-40,size(calibration,1))).';
    calibration(sub2ind(size(calibration),(1:size(calibration,1)).',columns))=NaN;
    test(:,200)=NaN;
    imputer=fit(patworks.preprocessing.FittedImputer(),calibration);
    predictor=fit(patworks.regression.PLS(NumComponents=2,Scale=false), ...
        imputer.transform(calibration),d.Cal.y);
    imputedTest=spectralData(imputer.transform(test),d.Axis,d.Test.y);
    prediction=predictor.predict(imputedTest.X);
    predictionPlot=patworks.plot.predicted(predictor,imputedTest,Names="test", ...
        Title="Held-out prediction after calibration-based imputation",Visible=visible);

    % Batches of 9 time points x 64 channels; PCA on the unfolded batches.
    stream=RandStream('mt19937ar','Seed',2401);
    time=linspace(0,1,9).'; channel=linspace(-1,1,64);
    first=(.3+time)*exp(-((channel+.3)/.22).^2);
    second=(1-time).^2*exp(-((channel-.4)/.16).^2);
    amplitude=linspace(.4,1.6,24);
    tensor=reshape(first,9,64,1).*reshape(amplitude,1,1,[]) ...
        +reshape(second,9,64,1).*reshape(.4+.2*sin(1:24),1,1,[]) ...
        +.005*randn(stream,9,64,24);
    multi=fit(patworks.multiway.MultiwayPCA(NumComponents=2,SampleMode=3),tensor(:,:,1:18));
    trainScores=multi.transform(tensor(:,:,1:18));
    testScores=multi.transform(tensor(:,:,19:24));
    reconstructed=multi.inverseTransform(testScores);

    % No patworks.plot function takes a tensor model, so the two views stay bespoke.
    tab10=patworks.plotting.internal.colorMap('tab10');
    tensorFigure=demoSupport.newFigure('Batch unfolding: scores and reconstruction',Visible=visible);
    layout=tiledlayout(tensorFigure,1,2,'TileSpacing','compact','Padding','compact');
    ax=nexttile(layout); patworks.plotting.internal.styleAxes(ax,Mode="scatter",Compact=true); hold(ax,'on');
    scatter(ax,trainScores(:,1),trainScores(:,2),45,tab10(1,:),'o','filled','DisplayName','Calibration batches');
    scatter(ax,testScores(:,1),testScores(:,2),55,tab10(2,:),'s','filled','DisplayName','New batches');
    patworks.plotting.internal.enableInteractiveLegend(legend(ax,'Location','best'));
    patworks.plot.internal.finish(ax,"PCA on time-by-channel batch profiles", ...
        "MultiwayPCA  ·  2 PC  ·  18 calibration batches","PC1 score","PC2 score");
    ax=nexttile(layout); patworks.plotting.internal.styleAxes(ax,Mode="spectral",Compact=true); hold(ax,'on');
    plot(ax,1:64,mean(tensor(:,:,19),1),'Color',tab10(1,:),'DisplayName','Observed');
    plot(ax,1:64,mean(reconstructed(:,:,1),1),'--','Color',tab10(2,:),'DisplayName','PCA reconstruction');
    patworks.plotting.internal.enableInteractiveLegend(legend(ax,'Location','best'));
    patworks.plot.internal.finish(ax,"First held-out batch","Time-averaged spectrum", ...
        "Spectral channel (index)","Mean intensity (a.u.)");
    figures=[predictionPlot.Figure,tensorFigure];

    metrics=struct('ImputedHeldoutRMSE',sqrt(mean((prediction-d.Test.y).^2)), ...
        'MissingCalibrationValues',nnz(isnan(calibration)), ...
        'TensorHeldoutRMSE',sqrt(mean((reconstructed-tensor(:,:,19:24)).^2,'all')), ...
        'SampleMode',multi.SampleMode,'TensorFeatureShape',multi.FeatureShape);
end

function [figures,metrics]=mixtureMembershipDemo(visible)
    % Two known pure spectra; calibration and held-out mixtures of them.
    coordinate=linspace(0,1,80);
    spectra=[exp(-((coordinate-.3)/.13).^2);exp(-((coordinate-.65)/.17).^2)];
    c=linspace(.05,.95,20).'; calibration=[c,1-c]*spectra;
    truth=[.12 .88;.27 .73;.43 .57;.61 .39;.78 .22;.93 .07];
    cls=fit(patworks.regression.CLS(PureSpectra=spectra,Algorithm="cnnls"),calibration);
    mcr=fit(patworks.decomposition.MCR(NumComponents=2, ...
        InitialSpectra=spectra,KnownSpectra=spectra),calibration);
    mixtures=patworks.SpectralData(truth*spectra,Axis=coordinate,AxisName="Spectral coordinate", ...
        Y=truth,ResponseNames=["Component A","Component B"],Name="held-out mixtures");
    clsPrediction=cls.predict(mixtures.X); mcrPrediction=mcr.predict(mixtures.X);
    pure=patworks.SpectralData(spectra,Axis=coordinate,AxisName="Spectral coordinate");
    pureFigure=patworks.plot.spectra(pure,ColorBy=["Component A";"Component B"],YLabel="Intensity", ...
        Title="Known pure-component spectra",Visible=visible);
    clsFigure=patworks.plot.predicted(cls,mixtures,Names="test", ...
        Title="CLS: held-out component A concentrations",Visible=visible);

    % SIMCA: two classes, then the two class means and one unrelated spectrum.
    t=linspace(-1,1,20).';
    variation=[t,.05*sin((1:20).'),.04*cos((1:20).'/2),.03*sin((1:20).'/3)];
    first=variation+[-4 0 0 0]; second=variation+[4 0 0 0];
    labels=[repmat("amber",20,1);repmat("violet",20,1)];
    simca=fit(patworks.classification.SIMCA(NumComponents=1,Rule="both"), ...
        [first;second],labels);
    queries=[mean(first,1);mean(second,1);100 100 100 100];
    qualification=simca.diagnostics(queries);
    samples=patworks.SpectralData([first;second;queries],AxisName="Generated variable");
    truthLabels=[labels;"query: amber mean";"query: violet mean";"query: unknown"];
    membershipPlot=patworks.plot.classScores(simca,samples,Truth=truthLabels, ...
        Title="An unknown spectrum can belong to no class",Visible=visible);
    figures=[pureFigure.Figure,clsFigure.Figure,membershipPlot.Figure];

    metrics=struct('CLSHeldoutRMSE',sqrt(mean((clsPrediction-truth).^2,'all')), ...
        'MCRHeldoutRMSE',sqrt(mean((mcrPrediction-truth).^2,'all')), ...
        'SIMCAMembership',qualification.Membership,'SIMCARejected',qualification.IsRejected);
end

function data=spectralData(X,axis,y)
    % Generated spectra on the simulated wavelength axis, with optional responses.
    if nargin<3
        y=[];
    end
    names=[];
    if ~isempty(y)
        names="Response";
    end
    data=patworks.SpectralData(X,Axis=axis,AxisName="Wavelength",AxisUnits="nm", ...
        Y=y,ResponseNames=names,Name="generated");
end
