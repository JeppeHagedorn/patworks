function result=demoMultiwayModels(options)
    %demoMultiwayModels - Compare true tensor models on generated spectra
    %   RESULT = demoMultiwayModels fits native CP and Tucker HOOI models
    %   to generated excitation/emission batches. Held-out reconstruction
    %   error and training objective histories are shown separately.
    %
    %   A second figure fits native N-PLS and independent-error MLPCA.
    %   Response prediction error is reported separately from tensor
    %   reconstruction and uncertainty-weighted projection loss.
    %   All observations are generated locally without a random stream.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.multiway.PARAFAC, patworks.multiway.Tucker,
    %       patworks.multiway.NPLS, patworks.multiway.MLPCA
    arguments
        options.Visible {mustBeTextScalar,mustBeMember(options.Visible,["on","off"])}=demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Compare true tensor models on generated spectra", ...
        "Inspect three excitation slices from one fluorescence sample. Which emission bands grow or shrink as excitation wavelength changes?");
    % @demo 1
    excitation=linspace(240,360,18);
    emission=linspace(380,620,24);
    a=[exp(-((excitation-275)/14).^2).',exp(-((excitation-330)/17).^2).'];
    b=[exp(-((emission-440)/25).^2).',exp(-((emission-550)/30).^2).'];
    % @end
    train=(1:32).'; test=(1:8).';
    concentrations=[1+.6*sin(train/5),.8+.4*cos(train/7)];
    testConcentrations=[1+.5*sin((test+2)/3),.8+.3*cos(test/4)];
    % @demo 1
    clean=outer(a(:,1),b(:,1),concentrations(:,1))+ ...
        outer(a(:,2),b(:,2),concentrations(:,2));
    X=clean+.002*sin(reshape(1:numel(clean),size(clean))/7);
    % @end
    testClean=outer(a(:,1),b(:,1),testConcentrations(:,1))+ ...
        outer(a(:,2),b(:,2),testConcentrations(:,2));
    Xtest=testClean+.002*cos(reshape(1:numel(testClean),size(testClean))/11);
    % @demo 1
    inputFigure = demoSupport.plotInput(emission,squeeze(X([4 9 14],:,1)), ...
        "Three emission slices from one excitation-emission matrix","Emission wavelength (nm)","Fluorescence intensity",options.Visible,"Excitation "+string(round(excitation([4 9 14])))+" nm");
    % @end
    demoSupport.observe(options.PauseBetweenSteps,inputFigure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Compare tensor decompositions", ...
        "Read recovery and held-out reconstruction before examining supervised and uncertainty-weighted models.");
    % @demo 2
    cp=patworks.multiway.PARAFAC(NumComponents=2,Center=false, ...
        MaxIterations=300,Tolerance=1e-9).fit(X);
    tucker=patworks.multiway.Tucker(Ranks=[2 2 2],Center=false, ...
        Algorithm="hooi",MaxIterations=100,Tolerance=1e-9).fit(X);
    cpTest=cp.reconstruct(Xtest); tuckerTest=tucker.reconstruct(Xtest);
    cpError=sqrt(squeeze(mean((cpTest-testClean).^2,[1 2])));
    tuckerError=sqrt(squeeze(mean((tuckerTest-testClean).^2,[1 2])));
    % @end
    palette=patworks.plotting.internal.colorMap('tab10');
    map=patworks.plotting.internal.colorMap('viridis');
    fig=demoSupport.newFigure('True tensor decompositions and held-out reconstruction',Visible=options.Visible);
    set(fig,'Units','pixels','Position',[60 60 1400 900],'DefaultAxesFontSize',11);
    layout=tiledlayout(fig,2,2,'TileSpacing','compact','Padding','compact');
    ax=nexttile(layout); imagesc(ax,emission,excitation,testClean(:,:,end));
    axis(ax,'xy'); colormap(ax,map); intensity=colorbar(ax);
    intensity.Label.String='Generated intensity';
    title(ax,'Generated held-out excitation/emission batch');
    xlabel(ax,'Emission wavelength (nm)'); ylabel(ax,'Excitation wavelength (nm)');
    ax=nexttile(layout); plot(ax,excitation,cp.Factors{1}(:,1), ...
        'Color',palette(1,:),'LineWidth',1.3); hold(ax,'on');
    plot(ax,excitation,cp.Factors{1}(:,2),'Color',palette(2,:),'LineWidth',1.3);
    title(ax,'CP retains separate factors for each spectral mode');
    xlabel(ax,'Excitation wavelength (nm)'); ylabel(ax,'Normalized fitted mode factor');
    legend(ax,{'Component 1','Component 2'},'Location','best'); grid(ax,'on');
    ax=nexttile(layout); plot(ax,test,cpError,'o-','Color',palette(1,:)); hold(ax,'on');
    plot(ax,test,tuckerError,'s-','Color',palette(2,:));
    title(ax,'Held-out reconstruction against clean batches');
    xlabel(ax,'Held-out batch'); ylabel(ax,'Reconstruction RMSE (generated intensity)');
    legend(ax,{'CP/PARAFAC','Tucker HOOI'},'Location','best'); grid(ax,'on');
    ax=nexttile(layout); energy=sum(X.^2,'all');
    semilogy(ax,0:cp.NumIterations,max(cp.ObjectiveHistory/energy,eps), ...
        'Color',palette(1,:),'LineWidth',1.3); hold(ax,'on');
    semilogy(ax,0:tucker.NumIterations,max(tucker.ObjectiveHistory/energy,eps), ...
        'Color',palette(2,:),'LineWidth',1.3);
    title(ax,'Training SSE; no global-optimum claim');
    xlabel(ax,'Completed iterations'); ylabel(ax,'Training SSE / input tensor energy');
    legend(ax,{'CP/PARAFAC','Tucker HOOI'},'Location','best'); grid(ax,'on');
    figures=fig;
    metrics=struct('TensorSize',size(X),'HeldoutTensorSize',size(Xtest), ...
        'CPHeldoutReconstructionRMSE',sqrt(mean((cpTest-testClean).^2,'all')), ...
        'TuckerHeldoutReconstructionRMSE',sqrt(mean((tuckerTest-testClean).^2,'all')), ...
        'CPNumIterations',cp.NumIterations,'CPConverged',cp.Converged, ...
        'CPTerminationReason',cp.TerminationReason, ...
        'TuckerNumIterations',tucker.NumIterations,'TuckerConverged',tucker.Converged, ...
        'TuckerTerminationReason',tucker.TerminationReason,'NativeFamilies',4);
    [predictionFigure,predictors]=nativePredictionDemo(X,Xtest,concentrations,testConcentrations,options.Visible,palette);
    figures(end+1)=predictionFigure;metrics.Predictors=predictors;
    result=demoSupport.result(mfilename,figures,metrics, ...
        ['Data are generated. CP factors have sign/permutation ambiguity; Tucker has an interaction core. ' ...
        'Training objectives and held-out reconstruction errors are different evidence. ' ...
        'Native N-PLS predicts responses; native MLPCA uses explicit independent-error uncertainties. ' ...
        'Iteration/convergence metadata are reported without a global-optimum claim.']);
    result.Figures = [result.Figures reshape(inputFigure,1,[])];
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
function [fig,metrics]=nativePredictionDemo(X,Xtest,C,Ctest,visible,palette)
    y=[2*C(:,1)-.4*C(:,2)+3,C(:,1)+C(:,2)-2];
    expected=[2*Ctest(:,1)-.4*Ctest(:,2)+3,Ctest(:,1)+Ctest(:,2)-2];
    npls=patworks.multiway.NPLS(NumComponents=2,Center=true).fit(X,y);
    prediction=npls.predict(Xtest);
    rows=(1:14).';
    matrix=sin(rows*(1:5)/13)+cos(rows*(1:5)/7)+.01*cos(rows.^2*(1:5));
    deviations=.4+.03*rows+.1*(1:5);
    weighted=patworks.multiway.MLPCA(NumComponents=1).fit( ...
        matrix,StandardDeviations=deviations);
    query=[1 -3 4 2 5;2 3 -1 4 1;4 1 2 -2 3];
    queryStd=[.1 4 .2 3 .5;.4 .1 2 .3 4;2 .3 .2 4 .1];
    diagnostics=weighted.diagnostics(query,StandardDeviations=queryStd);
    orthogonal=(query*weighted.Loadings)*weighted.Loadings.';
    ordinaryLoss=sum(((query-orthogonal)./queryStd).^2,2);
    fig=demoSupport.newFigure('Native tensor regression and uncertainty-weighted subspaces',Visible=visible);
    set(fig,'Units','pixels','Position',[80 80 1400 620],'DefaultAxesFontSize',11);
    layout=tiledlayout(fig,1,2,'TileSpacing','compact','Padding','compact');
    ax=nexttile(layout); scatter(ax,expected(:,1),prediction(:,1),40,palette(1,:),'filled'); hold(ax,'on');
    extent=[min(expected(:,1)),max(expected(:,1))]; plot(ax,extent,extent,'k--');
    xlabel(ax,'Generated held-out response 1'); ylabel(ax,'Fitted N-PLS prediction');
    title(ax,'True multiway supervised prediction'); grid(ax,'on');
    ax=nexttile(layout); bars=bar(ax,[diagnostics.WeightedResiduals,ordinaryLoss]);
    bars(1).FaceColor=palette(1,:); bars(2).FaceColor=palette(2,:);
    xlabel(ax,'New observation'); ylabel(ax,'Residual sum weighted by supplied inverse variances');
    title(ax,'One fitted MLPCA basis; two projection rules');
    legend(ax,{'Weighted projection','Orthogonal projection'},'Location','best'); grid(ax,'on');
    metrics=struct('NPLSHeldoutResponseRMSE',sqrt(mean((prediction-expected).^2,'all')), ...
        'NPLSConvergenceStatus',npls.TerminationReason,'NPLSConverged',npls.Converged, ...
        'NPLSNumComponentsFitted',npls.NumComponentsFitted,'NPLSIterations',npls.NumIterations, ...
        'MLPCAExitFlag',weighted.ExitFlag, ...
        'MLPCAConverged',weighted.Converged,'MLPCAWeightedProjectionLoss',diagnostics.WeightedResiduals, ...
        'MLPCAOrthogonalProjectionLoss',ordinaryLoss);
end
function X=outer(a,b,c)
    X=reshape(a,[],1,1).*reshape(b,1,[],1).*reshape(c,1,1,[]);
end
