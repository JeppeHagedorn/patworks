function result=demoNativeModels(options)
    %demoNativeModels - Explore eight native chemometric model families
    %   RESULT = demoNativeModels creates seven figures using generated
    %   mixtures, class observations and a smooth manifold. The workflows
    %   use native CLS, MCR, MLR, PCR, SIMCA, SVM-DA, UMAP and exact t-SNE.
    %   Serial execution needs only base MATLAB, with no vendor data.
    %
    %   RESULT = demoNativeModels(Visible="off",NJobs=1) hides figures.
    %   Scheduling is automatic when available. NJobs=1 is serial.
    %   serial fallback. Embedding optimization remains ordered and seeded.
    %
    %   Known spectra fix mixture identity; the MCR example is not blind
    %   component discovery. Separate generated test rows assess fitted
    %   concentration/response models. SIMCA can reject an unknown sample,
    %   whereas SVM is a closed-set classifier. UMAP transforms new rows
    %   against a fitted graph. Exact t-SNE is a training-only exploration.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.regression.CLS, patworks.classification.SIMCA,
    %       patworks.classification.SVMDA, patworks.decomposition.UMAP
    arguments
        options.Visible {mustBeTextScalar,mustBeMember(options.Visible,["on","off"])}=demoSupport.defaultVisibility()
        options.NJobs {patworks.internal.mustBeParallelJobs}="auto"
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Explore eight native chemometric model families", ...
        "Use generated examples with known mixtures, class membership, and data geometry to illustrate each model family.");
    originalPath=path;originalFolder=pwd;
    originalStream=RandStream.getGlobalStream();originalState=originalStream.State;
    cleanup=onCleanup(@() restoreCaller(originalPath,originalFolder,originalStream,originalState)); %#ok<NASGU>
    stream=RandStream('mt19937ar','Seed',9017);
    [mixtureFigures,mixtureMetrics]=mixtures(stream,options);
    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Inspect class membership and decision scores", ...
        "Compare the membership boundary with test class assignments. Which samples lie near a boundary?");
    % @demo 3
    [classFigures,classMetrics]=classification(stream,options);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,classFigures(1));
    demoSupport.reviewStep(options.PauseBetweenSteps,4,"Inspect the embedding of new rows", ...
        "Compare projecting new rows into a fitted embedding with embedding the observations jointly.");
    % @demo 4
    [embeddingFigure,embeddingMetrics]=embeddings(stream,options);
    % @end
    metrics=struct('Mixtures',mixtureMetrics,'Classification',classMetrics, ...
        'Embeddings',embeddingMetrics,'NativeFamilies',8,'VendorDependencyUsed',false, ...
        'NJobsRequested',options.NJobs);
    note=['All observations are generated and teaching settings are fixed. Known pure spectra identify CLS/MCR factors; this is not blind recovery. ', ...
        'Regression/classification test rows do not train the models. SIMCA membership and SVM scores are not probabilities. ', ...
        'UMAP keeps the training graph and coordinates fixed for new rows; exact t-SNE is transductive. ', ...
        'These small examples establish API behavior, not deployment accuracy or a timing comparison.'];
    result=demoSupport.result(mfilename,[mixtureFigures,classFigures,embeddingFigure],metrics,note);
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
function [figures,metrics]=mixtures(stream,options)
    % @demo 1
    coordinate=linspace(0,1,64);
    spectra=[exp(-((coordinate-.30)/.12).^2);.8*exp(-((coordinate-.66)/.16).^2)];
    C=.1+.9*rand(stream,60,2);Ctest=.1+.9*rand(stream,20,2);
    X=C*spectra+.001*randn(stream,60,64);
    Xtest=Ctest*spectra+.001*randn(stream,20,64);
    pure=patworks.SpectralData(spectra,Axis=coordinate,AxisName="Generated spectral coordinate");
    purePlot=patworks.plot.spectra(pure,ColorBy=["Component A";"Component B"],YLabel="Intensity", ...
        Title="Known spectra identify the two mixture factors",Visible=options.Visible);
    % @end
    y=C(:,1)-.4*C(:,2)+.003*randn(stream,60,1);
    ytest=Ctest(:,1)-.4*Ctest(:,2)+.003*randn(stream,20,1);
    demoSupport.observe(options.PauseBetweenSteps,purePlot.Figure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Start with the mixture and prediction models", ...
        "Inspect recovery of known components and external concentration prediction before moving to class membership and embeddings.");
    % @demo 2
    cls=patworks.regression.CLS(PureSpectra=spectra,Algorithm="cnnls",NJobs=options.NJobs).fit(X);
    mcr=patworks.decomposition.MCR(NumComponents=2,InitialSpectra=spectra, ...
        KnownSpectra=spectra,MaxIterations=30,NJobs=options.NJobs).fit(X);
    mlr=patworks.regression.MLR(NJobs=options.NJobs).fit(X,y);
    pcr=patworks.regression.PCR(NumComponents=2,NJobs=options.NJobs).fit(X,y);
    estimatedCLS=cls.predict(Xtest);estimatedMCR=mcr.predict(Xtest);
    predictedMLR=mlr.predict(Xtest);predictedPCR=pcr.predict(Xtest);
    % @end
    plain=patworks.regression.CLS(PureSpectra=spectra,Algorithm="ls",NJobs=options.NJobs).fit(X);
    signedTruth=[-.12 .8;.35 .4;.72 .2];signedX=signedTruth*spectra;
    signedLS=plain.predict(signedX);signedNNLS=cls.predict(signedX);

    % Held-out concentrations (CLS; MCR with the same fixed spectra is in the metrics).
    concentrations=patworks.SpectralData(Xtest,Axis=coordinate,AxisName="Generated spectral coordinate", ...
        Y=Ctest,ResponseNames=["Component A","Component B"],Name="separate test");
    clsPlot=patworks.plot.predicted(cls,concentrations,Names="test", ...
        Title="CLS: held-out component A concentrations",Visible=options.Visible);

    % MLR and two-PC regression side by side on the same separate test rows.
    responses=patworks.SpectralData(Xtest,Axis=coordinate,AxisName="Generated spectral coordinate", ...
        Y=ytest,ResponseNames="Response",Name="separate test");
    regressionFigure=demoSupport.newFigure('Separate test: MLR and PCR',Visible=options.Visible);
    layout=tiledlayout(regressionFigure,1,2,'TileSpacing','compact','Padding','compact');
    patworks.plot.predicted(mlr,responses,Names="test",Title="MLR",Parent=nexttile(layout));
    patworks.plot.predicted(pcr,responses,Names="test",Title="PCR, two components",Parent=nexttile(layout));

    % Constraint example: least squares can return negative concentrations.
    [constraintFigure,ax]=patworks.plotting.setupFigure(FigSize=[8.6 5.0],Visible=options.Visible,Mode="bar");
    hold(ax,'on'); tab10=patworks.plotting.internal.colorMap('tab10');
    bars=bar(ax,[signedLS(:,1),signedNNLS(:,1)],'grouped');
    bars(1).FaceColor=tab10(1,:); bars(2).FaceColor=tab10(2,:);
    bars(1).DisplayName='Algorithm = ls'; bars(2).DisplayName='Algorithm = cnnls';
    yline(ax,0,':','Color',[0.4 0.4 0.4],'HandleVisibility','off');
    patworks.plotting.internal.enableInteractiveLegend(legend(ax,'Location','best'));
    patworks.plot.internal.finish(ax,"Constraint example: intentionally signed mixtures", ...
        "True component A: -0.12, 0.35, 0.72","Generated challenge sample","Estimated component A");
    figures=[purePlot.Figure,clsPlot.Figure,regressionFigure,constraintFigure];
    demoSupport.observe(options.PauseBetweenSteps,clsPlot.Figure);
    metrics=struct('TrainingRows',60,'TestRows',20,'Variables',64, ...
        'CLSHeldoutConcentrationRMSE',sqrt(mean((estimatedCLS-Ctest).^2,'all')), ...
        'MCRHeldoutConcentrationRMSE',sqrt(mean((estimatedMCR-Ctest).^2,'all')), ...
        'MLRHeldoutResponseRMSE',sqrt(mean((predictedMLR-ytest).^2)), ...
        'PCRHeldoutResponseRMSE',sqrt(mean((predictedPCR-ytest).^2)), ...
        'MCRSpectraFixed',true,'MCRIterations',mcr.NumIterations,'MCRConverged',mcr.Converged, ...
        'SignedLSMinimum',min(signedLS,[],'all'),'ConstrainedMinimum',min(signedNNLS,[],'all'));
end
function [figures,metrics]=classification(stream,options)
    coordinate=(0:15)*(2*pi/16);
    basis=[cos(coordinate);sin(coordinate);cos(2*coordinate)];
    latent=[[-2+.3*randn(stream,30,1),.2*randn(stream,30,1)]; ...
        [2+.3*randn(stream,30,1),.2*randn(stream,30,1)]];
    latentTest=[[-2+.3*randn(stream,10,1),.2*randn(stream,10,1)]; ...
        [2+.3*randn(stream,10,1),.2*randn(stream,10,1)]];
    labels=[repmat("amber",30,1);repmat("violet",30,1)];
    testLabels=[repmat("amber",10,1);repmat("violet",10,1)];
    X=latent*basis(1:2,:)+.01*randn(stream,60,16);
    Xtest=latentTest*basis(1:2,:)+.01*randn(stream,20,16);
    % @demo 3
    simca=patworks.classification.SIMCA(NumComponents=2,NJobs=options.NJobs).fit(X,labels);
    svm=patworks.classification.SVMDA(Kernel="rbf",KernelScale=3, ...
        BoxConstraint=5,Tolerance=1e-4,MaxIterations=20000,NJobs=options.NJobs).fit(X,labels);
    % @end
    predicted=svm.predict(Xtest);
    queries=[[-2 0]*basis(1:2,:);[2 0]*basis(1:2,:);6*basis(3,:)];
    qualification=simca.diagnostics(queries);
    [confusion,classes]=patworks.metrics.confusionMatrix(testLabels,predicted);

    % SIMCA is open-set: test rows plus two class centres and one unknown direction.
    challenge=patworks.SpectralData([Xtest;queries],AxisName="Generated variable",Name="separate test");
    challengeLabels=[testLabels;"amber centre";"violet centre";"unknown direction"];
    simcaPlot=patworks.plot.classScores(simca,challenge,Truth=challengeLabels, ...
        Title="SIMCA: an unknown can belong to neither class",Visible=options.Visible);
    % SVM-DA is closed-set: every test row is assigned to a class.
    test=patworks.SpectralData(Xtest,AxisName="Generated variable", ...
        Samples=table(testLabels,'VariableNames',{'Class'}),Name="separate test");
    svmPlot=patworks.plot.confusion(svm,test,Title="SVM-DA: held-out counts, not probabilities", ...
        Visible=options.Visible);
    figures=[simcaPlot.Figure,svmPlot.Figure];
    metrics=struct('TrainingRows',60,'TestRows',20,'Variables',16, ...
        'SVMHeldoutAccuracy',mean(predicted==testLabels),'SVMConverged',svm.Converged, ...
        'SIMCAMembership',qualification.Membership,'SIMCAUnknownRejected',qualification.IsRejected(3), ...
        'SVMConfusion',confusion,'Classes',classes,'TestRowsUsedForFit',false);
end
function [fig,metrics]=embeddings(stream,options)
    t=linspace(-2.8,2.8,72).';queryT=linspace(-2.7,2.7,12).';
    coordinate=(0:15)*(2*pi/16);
    basis=[cos(coordinate);sin(coordinate);cos(2*coordinate);sin(2*coordinate)];
    X=[sin(t),cos(t),.12*t,.1*sin(3*t)]*basis+.002*randn(stream,72,16);
    query=[sin(queryT),cos(queryT),.12*queryT,.1*sin(3*queryT)]*basis;
    % @demo 4
    [umapY,umap]=patworks.decomposition.UMAP(NumNeighbors=8,MaxEpochs=150, ...
        TransformEpochs=40,RandomState=17,NJobs=options.NJobs).fitTransform(X);
    before=umap.Embedding;queryY=umap.transform(query);
    [tsneY,tsne]=patworks.decomposition.TSNE(Perplexity=8,MaxIterations=300, ...
        ExaggerationIterations=75,LearningRate=50,RandomState=17,NJobs=options.NJobs).fitTransform(X);
    % @end
    % Three coordinate systems side by side; no patworks.plot function draws embeddings.
    continuous=patworks.plotting.internal.colorMap('viridis');
    fig=newFigure('Native manifold exploration and fitted UMAP transform',options.Visible,[1510 560]);
    layout=tiledlayout(fig,1,3,'TileSpacing','compact','Padding','compact');
    ax=nexttile(layout);scatter(ax,sin(t),cos(t),30,t,'filled');
    colormap(ax,continuous);clim(ax,[-2.8 2.8]);axis(ax,'equal');
    xlabel(ax,'Generated sin(t)');ylabel(ax,'Generated cos(t)');title(ax,'Smooth generated manifold');
    scale=colorbar(ax);scale.Label.String='Generated progression t';
    ax=nexttile(layout);training=scatter(ax,umapY(:,1),umapY(:,2),28,t,'filled');hold(ax,'on');
    predicted=scatter(ax,queryY(:,1),queryY(:,2),70,queryT,'s','filled','MarkerEdgeColor','black');
    colormap(ax,continuous);clim(ax,[-2.8 2.8]);
    xlabel(ax,'UMAP coordinate 1');ylabel(ax,'UMAP coordinate 2');
    title(ax,'UMAP: new rows, fixed training coordinates');
    legend(ax,[training,predicted],{'Training','New rows'},'Location','best');
    ax=nexttile(layout);scatter(ax,tsneY(:,1),tsneY(:,2),30,t,'filled');
    colormap(ax,continuous);clim(ax,[-2.8 2.8]);
    xlabel(ax,'t-SNE coordinate 1');ylabel(ax,'t-SNE coordinate 2');title(ax,'Exact t-SNE: training-only exploration');
    metrics=struct('TrainingRows',72,'NewUMAPRows',12,'Variables',16, ...
        'UMAPTrainingUnchanged',isequal(umap.Embedding,before), ...
        'UMAPHeldoutFinite',all(isfinite(queryY),'all'), ...
        'UMAPEpochs',umap.MaxEpochs,'TSNEIterations',tsne.Iterations, ...
        'TSNEInitialKL',tsne.InitialKLDivergence,'TSNEFinalKL',tsne.KLDivergence, ...
        'TSNEOutOfSampleSupported',false,'LabelsUsedForEmbedding',false);
end
function fig=newFigure(name,visible,pixels)
    fig=demoSupport.newFigure(name,Visible=visible);
    fig.Units='pixels';fig.Position=[70 70 pixels];
    set(fig,'DefaultAxesFontSize',11);
end
function restoreCaller(searchPath,folder,stream,state)
    stream.State=state;RandStream.setGlobalStream(stream);
    if ~strcmp(path,searchPath),path(searchPath);end
    if ~strcmp(pwd,folder),cd(folder);end
end
