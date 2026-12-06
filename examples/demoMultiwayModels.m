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
        "Inspect the excitation-emission landscape of one fluorescence sample. Which emission bands grow or shrink as excitation wavelength changes?");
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
    inputPlot = patworks.plot.landscape(X(:,:,1),XAxis=emission,YAxis=excitation, ...
        XLabel="Emission wavelength (nm)",YLabel="Excitation wavelength (nm)", ...
        ColorLabel="Fluorescence intensity",Contours=6, ...
        Title="Excitation-emission landscape of training batch 1",Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,inputPlot.Figure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Compare tensor decompositions", ...
        "Read recovery and held-out reconstruction before examining supervised and uncertainty-weighted models.");
    % @demo 2
    cp=patworks.multiway.PARAFAC(NumComponents=2,Center=false, ...
        MaxIterations=300,Tolerance=1e-9,SampleMode=3).fit(X);
    tucker=patworks.multiway.Tucker(Ranks=[2 2 2],Center=false, ...
        Algorithm="hooi",MaxIterations=100,Tolerance=1e-9,SampleMode=3).fit(X);
    cpTest=cp.reconstruct(Xtest); tuckerTest=tucker.reconstruct(Xtest);
    cpError=sqrt(squeeze(mean((cpTest-testClean).^2,[1 2])));
    tuckerError=sqrt(squeeze(mean((tuckerTest-testClean).^2,[1 2])));
    % @end
    % What each CP component looks like in the two spectral modes.
    excitationPlot=patworks.plot.multiwayLoadings(cp,Mode=1,Axis=excitation, ...
        AxisLabel="Excitation wavelength (nm)",Title="CP excitation loadings",Visible=options.Visible);
    emissionPlot=patworks.plot.multiwayLoadings(cp,Mode=2,Axis=emission, ...
        AxisLabel="Emission wavelength (nm)",Title="CP emission loadings",Visible=options.Visible);
    % Where in the landscape does CP miss the clean held-out batch 1?
    residualPlot=patworks.plot.landscape(cpTest(:,:,1)-testClean(:,:,1),XAxis=emission,YAxis=excitation, ...
        XLabel="Emission wavelength (nm)",YLabel="Excitation wavelength (nm)", ...
        ColorLabel="Reconstruction residual (intensity)",Diverging=true, ...
        Title="CP reconstruction residual, held-out batch 1",Visible=options.Visible);
    comparisonFigure=decompositionComparison(test,cpError,tuckerError,cp,tucker,sum(X.^2,'all'),options.Visible);
    figures=[excitationPlot.Figure,emissionPlot.Figure,residualPlot.Figure,comparisonFigure];
    metrics=struct('TensorSize',size(X),'HeldoutTensorSize',size(Xtest), ...
        'CPHeldoutReconstructionRMSE',sqrt(mean((cpTest-testClean).^2,'all')), ...
        'TuckerHeldoutReconstructionRMSE',sqrt(mean((tuckerTest-testClean).^2,'all')), ...
        'CPNumIterations',cp.NumIterations,'CPConverged',cp.Converged, ...
        'CPTerminationReason',cp.TerminationReason, ...
        'TuckerNumIterations',tucker.NumIterations,'TuckerConverged',tucker.Converged, ...
        'TuckerTerminationReason',tucker.TerminationReason,'NativeFamilies',4);
    [predictionFigures,predictors]=nativePredictionDemo(X,Xtest,concentrations,testConcentrations,options.Visible);
    figures=[figures,predictionFigures]; metrics.Predictors=predictors;
    result=demoSupport.result(mfilename,figures,metrics, ...
        ['Data are generated. CP factors have sign/permutation ambiguity; Tucker has an interaction core. ' ...
        'Training objectives and held-out reconstruction errors are different evidence. ' ...
        'Native N-PLS predicts responses; native MLPCA uses explicit independent-error uncertainties. ' ...
        'Iteration/convergence metadata are reported without a global-optimum claim.']);
    result.Figures = [result.Figures inputPlot.Figure];
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
function [figures,metrics]=nativePredictionDemo(X,Xtest,C,Ctest,visible)
    y=[2*C(:,1)-.4*C(:,2)+3,C(:,1)+C(:,2)-2];
    expected=[2*Ctest(:,1)-.4*Ctest(:,2)+3,Ctest(:,1)+Ctest(:,2)-2];
    npls=patworks.multiway.NPLS(NumComponents=2,Center=true,SampleMode=3).fit(X,y);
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

    % N-PLS predicts from the tensor, which patworks.plot.predicted does not
    % take, so the held-out predictions go through the plotting engine.
    predictionPlot=patworks.plotting.PredictedVsActualPlot(expected(:,1),prediction(:,1), ...
        Label="Held-out batches");
    predictionFigure=predictionPlot.show(Visible=visible,Title="N-PLS: held-out response 1", ...
        XLabel="Generated response 1",YLabel="Predicted response 1");

    % One fitted MLPCA basis, two rules for projecting new observations.
    [lossFigure,ax]=patworks.plotting.setupFigure(FigSize=[8.6 5.0],Visible=visible,Mode="bar");
    hold(ax,'on'); tab10=patworks.plotting.internal.colorMap('tab10');
    bars=bar(ax,[diagnostics.WeightedResiduals,ordinaryLoss]);
    bars(1).FaceColor=tab10(1,:); bars(2).FaceColor=tab10(2,:);
    bars(1).DisplayName='Weighted projection'; bars(2).DisplayName='Orthogonal projection';
    patworks.plotting.internal.enableInteractiveLegend(legend(ax,'Location','best'));
    patworks.plot.internal.finish(ax,"One fitted MLPCA basis, two projection rules", ...
        "MLPCA  ·  1 PC  ·  supplied measurement standard deviations","New observation", ...
        "Inverse-variance weighted residual sum");
    figures=[predictionFigure,lossFigure];
    metrics=struct('NPLSHeldoutResponseRMSE',sqrt(mean((prediction-expected).^2,'all')), ...
        'NPLSConvergenceStatus',npls.TerminationReason,'NPLSConverged',npls.Converged, ...
        'NPLSNumComponentsFitted',npls.NumComponentsFitted,'NPLSIterations',npls.NumIterations, ...
        'MLPCAExitFlag',weighted.ExitFlag, ...
        'MLPCAConverged',weighted.Converged,'MLPCAWeightedProjectionLoss',diagnostics.WeightedResiduals, ...
        'MLPCAOrthogonalProjectionLoss',ordinaryLoss);
end
function fig=decompositionComparison(batches,cpError,tuckerError,cp,tucker,energy,visible)
    % CP and Tucker side by side: held-out error and the training objective.
    % These are diagnostics of two fits, which no patworks.plot function draws.
    tab10=patworks.plotting.internal.colorMap('tab10');
    fig=demoSupport.newFigure('CP and Tucker: held-out error and training objective',Visible=visible);
    layout=tiledlayout(fig,1,2,'TileSpacing','compact','Padding','compact');
    ax=nexttile(layout); patworks.plotting.internal.styleAxes(ax,Compact=true); hold(ax,'on');
    plot(ax,batches,cpError,'o-','Color',tab10(1,:),'DisplayName','CP/PARAFAC');
    plot(ax,batches,tuckerError,'s-','Color',tab10(2,:),'DisplayName','Tucker HOOI');
    patworks.plotting.internal.enableInteractiveLegend(legend(ax,'Location','best'));
    patworks.plot.internal.finish(ax,"Held-out reconstruction","Against the clean generated batches", ...
        "Held-out batch","Reconstruction RMSE (intensity)");
    ax=nexttile(layout); patworks.plotting.internal.styleAxes(ax,Compact=true); hold(ax,'on');
    semilogy(ax,0:cp.NumIterations,max(cp.ObjectiveHistory/energy,eps),'Color',tab10(1,:), ...
        'LineWidth',1.3,'DisplayName','CP/PARAFAC');
    semilogy(ax,0:tucker.NumIterations,max(tucker.ObjectiveHistory/energy,eps),'Color',tab10(2,:), ...
        'LineWidth',1.3,'DisplayName','Tucker HOOI');
    ax.YScale='log';
    patworks.plotting.internal.enableInteractiveLegend(legend(ax,'Location','best'));
    patworks.plot.internal.finish(ax,"Training objective","No global-optimum claim", ...
        "Completed iterations","Training SSE / tensor energy");
end
function X=outer(a,b,c)
    X=reshape(a,[],1,1).*reshape(b,1,[],1).*reshape(c,1,1,[]);
end
