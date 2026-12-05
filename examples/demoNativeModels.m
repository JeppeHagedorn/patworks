function result=demoNativeModels(options)
    %demoNativeModels - Explore eight native chemometric model families
    %   RESULT = demoNativeModels creates three figures using generated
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
    palette=patworks.plotting.internal.colorMap('tab10');
    continuous=patworks.plotting.internal.colorMap('viridis');
    [mixtureFigure,mixtureMetrics]=mixtures(stream,options,palette);
    demoSupport.observe(options.PauseBetweenSteps,mixtureFigure);
    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Inspect class membership and decision scores", ...
        "Compare the membership boundary with test class assignments. Which samples lie near a boundary?");
    % @demo 3
    [classFigure,classMetrics]=classification(stream,options,palette,continuous);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,classFigure);
    demoSupport.reviewStep(options.PauseBetweenSteps,4,"Inspect the embedding of new rows", ...
        "Compare projecting new rows into a fitted embedding with embedding the observations jointly.");
    % @demo 4
    [embeddingFigure,embeddingMetrics]=embeddings(stream,options,continuous);
    % @end
    metrics=struct('Mixtures',mixtureMetrics,'Classification',classMetrics, ...
        'Embeddings',embeddingMetrics,'NativeFamilies',8,'VendorDependencyUsed',false, ...
        'NJobsRequested',options.NJobs);
    note=['All observations are generated and teaching settings are fixed. Known pure spectra identify CLS/MCR factors; this is not blind recovery. ', ...
        'Regression/classification test rows do not train the models. SIMCA membership and SVM scores are not probabilities. ', ...
        'UMAP keeps the training graph and coordinates fixed for new rows; exact t-SNE is transductive. ', ...
        'These small examples establish API behavior, not deployment accuracy or a timing comparison.'];
    result=demoSupport.result(mfilename,[mixtureFigure,classFigure,embeddingFigure],metrics,note);
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
function [fig,metrics]=mixtures(stream,options,palette)
    % @demo 1
    coordinate=linspace(0,1,64);
    spectra=[exp(-((coordinate-.30)/.12).^2);.8*exp(-((coordinate-.66)/.16).^2)];
    C=.1+.9*rand(stream,60,2);Ctest=.1+.9*rand(stream,20,2);
    X=C*spectra+.001*randn(stream,60,64);
    Xtest=Ctest*spectra+.001*randn(stream,20,64);
    % @end
    y=C(:,1)-.4*C(:,2)+.003*randn(stream,60,1);
    ytest=Ctest(:,1)-.4*Ctest(:,2)+.003*randn(stream,20,1);
    fig=newFigure('Native mixtures and response calibration',options.Visible,[1340 850]);
    layout=tiledlayout(fig,2,2,'TileSpacing','compact','Padding','compact');
    % @demo 1
    ax=nexttile(layout);plot(ax,coordinate,spectra(1,:),'Color',palette(1,:),'LineWidth',1.4);hold(ax,'on');
    plot(ax,coordinate,spectra(2,:),'Color',palette(2,:),'LineWidth',1.4);
    % @end
    title(ax,'Known spectra identify the two mixture factors');
    xlabel(ax,'Generated spectral coordinate');ylabel(ax,'Intensity');
    legend(ax,{'Component A','Component B'},'Location','best');
    demoSupport.observe(options.PauseBetweenSteps,fig);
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
    ax=nexttile(layout);scatter(ax,Ctest(:,1),estimatedCLS(:,1),35,palette(1,:),'o','filled');hold(ax,'on');
    scatter(ax,Ctest(:,1),estimatedMCR(:,1),65,palette(2,:),'x','LineWidth',1.3);
    plot(ax,[0 1],[0 1],'--','Color',palette(8,:));
    title(ax,'Separate test: component A concentrations');
    xlabel(ax,'Generated concentration');ylabel(ax,'Estimated concentration');
    legend(ax,{'Native CLS','MCR with fixed spectra','Identity'},'Location','best');
    ax=nexttile(layout);scatter(ax,ytest,predictedMLR,35,palette(1,:),'o','filled');hold(ax,'on');
    scatter(ax,ytest,predictedPCR,55,palette(2,:),'s');
    limits=[min([ytest;predictedMLR;predictedPCR]),max([ytest;predictedMLR;predictedPCR])];
    plot(ax,limits,limits,'--','Color',palette(8,:));
    title(ax,'Separate test: fitted MLR and two-PC regression');
    xlabel(ax,'Generated response');ylabel(ax,'Predicted response');
    legend(ax,{'MLR','PCR, two components','Identity'},'Location','best');
    ax=nexttile(layout);bars=bar(ax,[signedLS(:,1),signedNNLS(:,1)],'grouped');
    bars(1).FaceColor=palette(1,:);bars(2).FaceColor=palette(2,:);
    yline(ax,0,'Color',palette(8,:));
    title(ax,'Constraint example: intentionally signed mixtures');
    xlabel(ax,'Generated challenge sample');ylabel(ax,'Estimated component A');
    legend(ax,{'Algorithm = ls','Algorithm = cnnls'},'Location','best');
    metrics=struct('TrainingRows',60,'TestRows',20,'Variables',64, ...
        'CLSHeldoutConcentrationRMSE',sqrt(mean((estimatedCLS-Ctest).^2,'all')), ...
        'MCRHeldoutConcentrationRMSE',sqrt(mean((estimatedMCR-Ctest).^2,'all')), ...
        'MLRHeldoutResponseRMSE',sqrt(mean((predictedMLR-ytest).^2)), ...
        'PCRHeldoutResponseRMSE',sqrt(mean((predictedPCR-ytest).^2)), ...
        'MCRSpectraFixed',true,'MCRIterations',mcr.NumIterations,'MCRConverged',mcr.Converged, ...
        'SignedLSMinimum',min(signedLS,[],'all'),'ConstrainedMinimum',min(signedNNLS,[],'all'));
end
function [fig,metrics]=classification(stream,options,palette,continuous)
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
    fig=newFigure('Native open-set SIMCA and closed-set SVM-DA',options.Visible,[1340 850]);
    layout=tiledlayout(fig,2,2,'TileSpacing','compact','Padding','compact');
    ax=nexttile(layout);hold(ax,'on');
    first=scatter(ax,latent(1:30,1),latent(1:30,2),25,palette(1,:),'o','filled');
    second=scatter(ax,latent(31:60,1),latent(31:60,2),25,palette(2,:),'o','filled');
    testA=scatter(ax,latentTest(1:10,1),latentTest(1:10,2),55,palette(1,:),'s');
    testB=scatter(ax,latentTest(11:20,1),latentTest(11:20,2),55,palette(2,:),'s');
    title(ax,'Generated class coordinates: training and test');
    xlabel(ax,'Generated latent coordinate 1');ylabel(ax,'Generated latent coordinate 2');
    legend(ax,[first,second,testA,testB],{'Amber training','Violet training','Amber test','Violet test'},'Location','best');
    ax=nexttile(layout);imagesc(ax,double(qualification.Membership),[0 1]);
    colormap(ax,palette([8 1],:));
    ax.XTick=1:2;ax.XTickLabel=cellstr(simca.Classes);
    ax.YTick=1:3;ax.YTickLabel={'Known amber','Known violet','Unknown direction'};
    title(ax,'SIMCA: an unknown can belong to neither class');
    xlabel(ax,'Independent class model');
    scale=colorbar(ax);scale.Ticks=[0 1];scale.TickLabels={'No','Yes'};
    ax=nexttile(layout);imagesc(ax,confusion);colormap(ax,continuous);colorbar(ax);
    ax.XTick=1:2;ax.XTickLabel=cellstr(string(classes));
    ax.YTick=1:2;ax.YTickLabel=cellstr(string(classes));
    xlabel(ax,'Predicted class');ylabel(ax,'Generated class');
    title(ax,'SVM-DA: held-out counts, not probabilities');
    annotateCounts(ax,confusion);
    ax=nexttile(layout);hold(ax,'on');
    modelIndex=[1;2;1];rowIndex=(1:3).';
    q=qualification.ReducedQ(sub2ind([3 2],rowIndex,modelIndex));
    t2=qualification.ReducedT2(sub2ind([3 2],rowIndex,modelIndex));
    points=gobjects(1,3);role=[1 2 4];
    for index=1:3
        points(index)=scatter(ax,max(q(index),1e-4),max(t2(index),1e-4),60,palette(role(index),:),'filled');
    end
    ax.XScale='log';ax.YScale='log';
    xline(ax,1,'--','Color',palette(4,:));yline(ax,1,'--','Color',palette(4,:));
    xlabel(ax,'Q / class Q limit');ylabel(ax,'T^2 / class T^2 limit');
    title(ax,'SIMCA calibration limits: both ratios must be at most one');
    legend(ax,points,{'Known amber, own model','Known violet, own model','Unknown, amber model'},'Location','best');
    metrics=struct('TrainingRows',60,'TestRows',20,'Variables',16, ...
        'SVMHeldoutAccuracy',mean(predicted==testLabels),'SVMConverged',svm.Converged, ...
        'SIMCAMembership',qualification.Membership,'SIMCAUnknownRejected',qualification.IsRejected(3), ...
        'SVMConfusion',confusion,'Classes',classes,'TestRowsUsedForFit',false);
end
function [fig,metrics]=embeddings(stream,options,continuous)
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
function annotateCounts(ax,counts)
    for row=1:size(counts,1)
        for column=1:size(counts,2)
            color='white';if counts(row,column)>.5*max(counts,[],'all'),color='black';end
            text(ax,column,row,string(counts(row,column)),'Color',color, ...
                'HorizontalAlignment','center','FontWeight','bold');
        end
    end
end
function restoreCaller(searchPath,folder,stream,state)
    stream.State=state;RandStream.setGlobalStream(stream);
    if ~strcmp(path,searchPath),path(searchPath);end
    if ~strcmp(pwd,folder),cd(folder);end
end
