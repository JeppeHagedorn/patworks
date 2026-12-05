function result=demoModelExpansion(options)
    %demoModelExpansion - Explore nuisance, mixture and qualification models
    %   RESULT = demoModelExpansion shows compact GLSW, signed-distance
    %   contributions, train-only imputation and explicitly unfolded PCA.
    %   The third figure uses native CLS/MCR and SIMCA. A fourth compares
    %   ROBPCA/RSIMPLS with classical fits on controlled contamination.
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
    % @end
    colors=patworks.plotting.internal.colorMap('tab10');
    figures=gobjects(0);
    % @demo 1
    inputFigure = demoSupport.plotInput(d.Axis,[d.Test.Clean(1,:);d.Test.Interference(1,:)], ...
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
    contribution=patworks.inspector.modelContributions(model,unusual,XAxis=d.Axis);
    % @end
    fig=demoSupport.newFigure('Nuisance filtering and wavelength explanations',Visible=options.Visible);
    fig.Position(3:4)=[12 8]; figures(end+1)=fig;
    layout=tiledlayout(fig,2,2,'TileSpacing','compact','Padding','compact');
    ax=nexttile(layout); plot(ax,d.Axis,d.Test.Clean(1,:),'Color',colors(1,:)); hold(ax,'on');
    plot(ax,d.Axis,d.Test.Interference(1,:),'Color',colors(2,:));
    title(ax,'A held-out spectrum with added interference');
    xlabel(ax,'Simulated wavelength (nm)'); ylabel(ax,'Intensity');
    legend(ax,{'Clean reference','Observed'},'Location','best');
    ax=nexttile(layout); plot(ax,d.Axis,clean(1,:),'Color',colors(1,:)); hold(ax,'on');
    plot(ax,d.Axis,corrected(1,:),'Color',colors(2,:));
    title(ax,'The same fitted filter is applied to both');
    xlabel(ax,'Simulated wavelength (nm)'); ylabel(ax,'Filtered intensity');
    legend(ax,{'Filtered clean reference','Filtered observed'},'Location','best');
    ax=nexttile(layout); plot(ax,d.Axis,contribution.QContributions,'Color',colors(1,:));
    title(ax,'Variables driving the new residual peak');
    xlabel(ax,'Simulated wavelength (nm)'); ylabel(ax,'Squared Q amplitude');
    ax=nexttile(layout); plot(ax,d.Axis,contribution.T2Contributions,'Color',colors(2,:));
    title(ax,'Variables carrying normalized score distance');
    xlabel(ax,'Simulated wavelength (nm)'); ylabel(ax,'Squared T2 amplitude');
    metrics=struct('RawInterferenceRMSE',sqrt(mean((d.Test.Interference-d.Test.Clean).^2,'all')), ...
        'FilteredInterferenceRMSE',sqrt(mean((corrected-clean).^2,'all')), ...
        'RetainedNuisanceDirections',size(glsw.Basis,2), ...
        'AnomalousSampleQ',contribution.QResiduals,'AnomalousSampleT2',contribution.HotellingT2);
    demoSupport.observe(options.PauseBetweenSteps,fig);
    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Handle missing entries and repeated scans", ...
        "Which rows supplied the imputation model, and what structure is preserved when a tensor is unfolded?");
    % @demo 3
    [fig,missingMetrics]=missingAndTensorDemo(d,options.Visible,colors);
    % @end
    figures(end+1)=fig; metrics.MissingAndTensor=missingMetrics;
    demoSupport.observe(options.PauseBetweenSteps,fig);
    demoSupport.reviewStep(options.PauseBetweenSteps,4,"Separate mixtures and test class membership", ...
        "Compare predicted mixture fractions with known fractions, then examine the class membership decision.");
    % @demo 4
    [fig,mixtureMetrics]=mixtureMembershipDemo(options.Visible,colors);
    % @end
    figures(end+1)=fig;metrics.MixturesAndMembership=mixtureMetrics;metrics.NativeEngine=true;
    demoSupport.observe(options.PauseBetweenSteps,fig);
    demoSupport.reviewStep(options.PauseBetweenSteps,5,"Challenge the model with contaminated calibration rows", ...
        "Inspect the recovered subspace and the prediction error on the independently generated clean test set.");
    % @demo 5
    [fig,robustMetrics]=robustContaminationDemo(options.Visible,colors);
    % @end
    figures(end+1)=fig;metrics.RobustModels=robustMetrics;
    result=demoSupport.result(mfilename,figures,metrics, ...
        'Generated data illustrate conventions: filtering changes signal too; imputation learns training rows only; unfolding PCA is distinct from PARAFAC; fixed pure spectra identify mixtures. Attributed ROBPCA/RSIMPLS fits use fixed teaching settings, known contamination roles and independent clean regression test rows; these examples do not establish general deployment accuracy.');
    result.Figures = [result.Figures reshape(inputFigure,1,[])];
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
function [fig,metrics]=robustContaminationDemo(visible,colors)
    stream=RandStream('mt19937ar','Seed',123);
    [basis,~]=qr(randn(stream,8));truth=basis(:,1:2);
    regular=randn(stream,80,2)*diag([3 1.5])*truth'+.015*randn(stream,80,8);
    contaminated=randn(stream,14,2)*truth'+35*basis(:,3)'+.02*randn(stream,14,8);
    X=[regular;contaminated];
    robustPCA=patworks.decomposition.RobustPCA(NumComponents=2,NumTrials=40,RandomState=23).fit(X);
    [~,~,ordinaryBasis]=svd(X-mean(X,1),'econ');ordinaryBasis=ordinaryBasis(:,1:2);
    robustSubspaceError=norm(robustPCA.XLoadings*robustPCA.XLoadings'-truth*truth','fro');
    ordinarySubspaceError=norm(ordinaryBasis*ordinaryBasis'-truth*truth','fro');
    stream=RandStream('mt19937ar','Seed',92);
    Xgood=randn(stream,80,2);Ygood=2+Xgood*[3;-2]+.03*randn(stream,80,1);
    Xbad=8+randn(stream,14,2);Ybad=-100+2*randn(stream,14,1);
    Xcal=[Xgood;Xbad];Ycal=[Ygood;Ybad];
    Xtest=randn(stream,30,2);Ytest=2+Xtest*[3;-2];
    robustPLS=patworks.regression.RobustPLS(NumComponents=2,NumTrials=40,RandomState=23).fit(Xcal,Ycal);
    ordinaryCoefficients=[Xcal ones(size(Xcal,1),1)]\Ycal;
    predictedRobust=robustPLS.predict(Xtest);
    predictedOrdinary=[Xtest ones(size(Xtest,1),1)]*ordinaryCoefficients;
    independentPrediction=Xtest*robustPLS.Coef'+robustPLS.Intercept;
    predictionAgreement=max(abs(predictedRobust-independentPrediction));
    assert(predictionAgreement<1e-10,'patworks:demos:RobustPrediction', ...
        'Fitted robust predictions must agree with original-unit coefficients.');
    fig=demoSupport.newFigure('Native ROBPCA and RSIMPLS with controlled contamination',Visible=visible);
    set(fig,'Units','pixels','Position',[70 70 1400 900],'DefaultAxesFontSize',11);
    layout=tiledlayout(fig,2,2,'TileSpacing','compact','Padding','compact');
    ax=nexttile(layout);scatter(ax,regular*truth(:,1),regular*basis(:,3),25,colors(1,:),'o','filled');
    hold(ax,'on');scatter(ax,contaminated*truth(:,1),contaminated*basis(:,3),40,colors(2,:),'x');
    xlabel(ax,'Known signal direction');ylabel(ax,'Known orthogonal contamination direction');
    title(ax,'Generated calibration roles are known');
    legend(ax,{'Regular observations','Added contamination'},'Location','best');grid(ax,'on');
    ax=nexttile(layout);bars=bar(ax,[ordinarySubspaceError robustSubspaceError],'FaceColor','flat');
    bars.CData=colors([8 1],:);xticks(ax,1:2);xticklabels(ax,{'Classical PCA','ROBPCA'});
    ylabel(ax,'Frobenius distance between fitted and true projectors');
    title(ax,'Independent known-subspace comparison');grid(ax,'on');
    ax=nexttile(layout);scatter(ax,Ytest,predictedOrdinary,35,colors(8,:),'x');hold(ax,'on');
    scatter(ax,Ytest,predictedRobust,35,colors(1,:),'o','filled');
    limits=[min(Ytest),max(Ytest)];plot(ax,limits,limits,'--','Color',colors(2,:));
    xlabel(ax,'Generated clean test response');ylabel(ax,'Prediction');
    title(ax,'Separate clean test rows: no test fitting');
    legend(ax,{'Classical least squares','RSIMPLS','Identity'},'Location','best');grid(ax,'on');
    ax=nexttile(layout);errors=[patworks.metrics.rmse(Ytest,predictedOrdinary), ...
        patworks.metrics.rmse(Ytest,predictedRobust)];
    bars=bar(ax,errors,'FaceColor','flat');bars.CData=colors([8 1],:);
    xticks(ax,1:2);xticklabels(ax,{'Classical least squares','RSIMPLS'});
    ylabel(ax,'Clean test RMSE (generated response units)');
    title(ax,'One controlled contamination scenario');grid(ax,'on');
    metrics=struct('RegularCalibrationRows',80,'ContaminatedCalibrationRows',14, ...
        'IndependentTestRows',30,'NumTrials',40, ...
        'PCATrueSubspaceError',ordinarySubspaceError,'RobustPCATrueSubspaceError',robustSubspaceError, ...
        'ClassicalRegressionTestRMSE',errors(1),'RobustPLSTestRMSE',errors(2), ...
        'PredictionAlgebraMaxError',predictionAgreement, ...
        'RobustPCAExcludedContaminatedRows',nnz(~robustPCA.InlierMask(81:end)), ...
        'RobustPLSExcludedContaminatedRows',nnz(~robustPLS.TrainingWeights(81:end)));
end
function [fig,metrics]=missingAndTensorDemo(d,visible,colors)
    calibration=d.Cal.Noisy; test=d.Test.Noisy;
    columns=round(linspace(40,size(calibration,2)-40,size(calibration,1))).';
    calibration(sub2ind(size(calibration),(1:size(calibration,1)).',columns))=NaN;
    test(:,200)=NaN;
    imputer=fit(patworks.preprocessing.FittedImputer(),calibration);
    predictor=fit(patworks.regression.PLS(NumComponents=2,Scale=false), ...
        imputer.transform(calibration),d.Cal.y);
    prediction=predictor.predict(imputer.transform(test));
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
    fig=demoSupport.newFigure('Train-only missing values and batch unfolding',Visible=visible);
    fig.Position(3:4)=[12 8]; layout=tiledlayout(fig,2,2,'TileSpacing','compact','Padding','compact');
    ax=nexttile(layout); imagesc(ax,isnan(calibration));
    colormap(ax,colors([8 1],:));
    title(ax,'Artificially hidden calibration measurements');
    xlabel(ax,'Spectral variable'); ylabel(ax,'Calibration sample');
    colorScale=colorbar(ax); colorScale.Ticks=[0 1]; colorScale.TickLabels={'Observed','Missing'};
    ax=nexttile(layout); scatter(ax,d.Test.y,prediction,45,colors(1,:),'filled'); hold(ax,'on');
    limits=[min([d.Test.y;prediction]),max([d.Test.y;prediction])];
    plot(ax,limits,limits,'--','Color',colors(8,:));
    title(ax,'Held-out prediction after calibration-based imputation'); xlabel(ax,'Observed response'); ylabel(ax,'Predicted response');
    ax=nexttile(layout); scatter(ax,trainScores(:,1),trainScores(:,2),45,colors(1,:),'o','filled'); hold(ax,'on');
    scatter(ax,testScores(:,1),testScores(:,2),55,colors(2,:),'s','filled');
    title(ax,'PCA on time-by-channel batch profiles'); xlabel(ax,'PC1 score'); ylabel(ax,'PC2 score');
    legend(ax,{'Calibration batches','New batches'},'Location','best');
    ax=nexttile(layout); plot(ax,1:64,mean(tensor(:,:,19),1),'Color',colors(1,:)); hold(ax,'on');
    plot(ax,1:64,mean(reconstructed(:,:,1),1),'--','Color',colors(2,:));
    title(ax,'First held-out batch: time-averaged spectrum'); xlabel(ax,'Simulated spectral channel'); ylabel(ax,'Mean intensity');
    legend(ax,{'Observed','PCA reconstruction'},'Location','best');
    metrics=struct('ImputedHeldoutRMSE',sqrt(mean((prediction-d.Test.y).^2)), ...
        'MissingCalibrationValues',nnz(isnan(calibration)), ...
        'TensorHeldoutRMSE',sqrt(mean((reconstructed-tensor(:,:,19:24)).^2,'all')), ...
        'SampleMode',multi.SampleMode,'TensorFeatureShape',multi.FeatureShape);
end
function [fig,metrics]=mixtureMembershipDemo(visible,colors)
    axis=linspace(0,1,80);
    spectra=[exp(-((axis-.3)/.13).^2);exp(-((axis-.65)/.17).^2)];
    c=linspace(.05,.95,20).'; calibration=[c,1-c]*spectra;
    truth=[.12 .88;.27 .73;.43 .57;.61 .39;.78 .22;.93 .07];
    test=truth*spectra;
    cls=fit(patworks.regression.CLS(PureSpectra=spectra,Algorithm="cnnls"),calibration);
    mcr=fit(patworks.decomposition.MCR(NumComponents=2, ...
        InitialSpectra=spectra,KnownSpectra=spectra),calibration);
    clsPrediction=cls.predict(test); mcrPrediction=mcr.predict(test);
    t=linspace(-1,1,20).';
    variation=[t,.05*sin((1:20).'),.04*cos((1:20).'/2),.03*sin((1:20).'/3)];
    first=variation+[-4 0 0 0]; second=variation+[4 0 0 0];
    labels=[repmat("amber",20,1);repmat("violet",20,1)];
    simca=fit(patworks.classification.SIMCA(NumComponents=1,Rule="both"), ...
        [first;second],labels);
    qualification=simca.diagnostics([mean(first,1);mean(second,1);100 100 100 100]);
    fig=demoSupport.newFigure('Native CLS, constrained MCR and SIMCA',Visible=visible);
    fig.Position(3:4)=[12 8]; layout=tiledlayout(fig,2,2,'TileSpacing','compact','Padding','compact');
    ax=nexttile(layout); plot(ax,axis,spectra(1,:),'Color',colors(1,:)); hold(ax,'on');
    plot(ax,axis,spectra(2,:),'Color',colors(2,:));
    title(ax,'Known synthetic pure-component spectra'); xlabel(ax,'Simulated spectral coordinate'); ylabel(ax,'Intensity');
    legend(ax,{'Component A','Component B'},'Location','best');
    ax=nexttile(layout); scatter(ax,truth(:,1),clsPrediction(:,1),45,colors(1,:),'o','filled'); hold(ax,'on');
    scatter(ax,truth(:,1),mcrPrediction(:,1),70,colors(2,:),'x');
    plot(ax,[0 1],[0 1],'--','Color',colors(8,:));
    title(ax,'Held-out component A concentrations'); xlabel(ax,'Known concentration'); ylabel(ax,'Estimated concentration');
    legend(ax,{'CLS','MCR with fixed spectra','Identity'},'Location','best');
    ax=nexttile(layout); imagesc(ax,double(qualification.Membership),[0 1]);
    colormap(ax,colors([8 1],:));
    ax.XTick=1:2; ax.XTickLabel=cellstr(simca.Classes);
    ax.YTick=1:3; ax.YTickLabel={'Known amber','Known violet','Unknown'};
    title(ax,'Independent SIMCA class memberships'); xlabel(ax,'Class model');
    colorScale=colorbar(ax); colorScale.Ticks=[0 1]; colorScale.TickLabels={'No','Yes'};
    ax=nexttile(layout); bars=bar(ax,sum(qualification.Membership,2),'FaceColor','flat');
    bars.CData=colors([1 2 4],:); ax.XTick=1:3;
    ax.XTickLabel={'Known amber','Known violet','Unknown'};
    ylim(ax,[0 2]); ax.YTick=0:2;
    title(ax,'An unknown spectrum can belong to no class'); ylabel(ax,'Membership count');
    metrics=struct('CLSHeldoutRMSE',sqrt(mean((clsPrediction-truth).^2,'all')), ...
        'MCRHeldoutRMSE',sqrt(mean((mcrPrediction-truth).^2,'all')), ...
        'SIMCAMembership',qualification.Membership,'SIMCARejected',qualification.IsRejected);
end
