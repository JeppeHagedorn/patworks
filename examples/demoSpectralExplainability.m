function result=demoSpectralExplainability(options)
    %demoSpectralExplainability - Explain spectral prediction models
    %   RESULT = demoSpectralExplainability demonstrates grouped predictor
    %   permutation, local interventional Shapley values and raw-channel
    %   PDP/ALE on generated spectra with a separate analytical linear truth.
    %   The predictive pipeline is fitted on calibration rows only.
    %
    %   RESULT = demoSpectralExplainability(Visible="off",IncludeSVM=true)
    %   hides the figure and adds optional SVM regression importance when
    %   Statistics and Machine Learning Toolbox is available. The native
    %   demonstration requires no optional product. No model is refitted
    %   while explaining it; test responses only score held-out importance.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.explain.PredictionGateway,
    %       patworks.explain.permutationShapley
    arguments
        options.Visible {mustBeTextScalar,mustBeMember(options.Visible,["on","off"])}="on"
        options.IncludeSVM (1,1) {mustBeA(options.IncludeSVM,'logical')}=false
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Explain spectral prediction models", ...
        "Compare the mean training and holdout spectra. Would a visible mean difference by itself tell you which band matters to the fitted predictor?");
    original=RandStream.getGlobalStream(); originalState=original.State;
    cleanup=onCleanup(@() restoreStream(original,originalState)); %#ok<NASGU>
    stream=RandStream('mt19937ar','Seed',912);
    % @demo 1
    axis=linspace(1100,2300,60);
    peaks=exp(-((axis-[1250;1700;2050])/75).^2);
    X=randn(stream,84,3)*peaks+.05*randn(stream,84,60);
    beta=zeros(60,1); beta(8:15)=.1; beta(31:38)=-.08;
    y=2+X*beta+.03*randn(stream,84,1);
    train=(1:60).'; test=(61:84).'; metadata=struct('XAxis',axis,'XAxisUnits',"nm");
    roles=repmat("calibration",84,1); roles(test)="test";
    generated=patworks.SpectralData(X,Axis=axis,AxisName="Wavelength",AxisUnits="nm",Y=y, ...
        ResponseNames="Response",Samples=table(roles,'VariableNames',{'Role'}),Name="generated");
    meansPlot=patworks.plot.spectra(generated,ColorBy="role",Summary="mean",YLabel="Generated signal", ...
        Title="Calibration and independent holdout means",Visible=options.Visible);
    % @end
    template=patworks.Pipeline({patworks.preprocessing.StandardScaler(WithStd=false), ...
        patworks.regression.PLS(NumComponents=4,Scale=false)});
    demoSupport.observe(options.PauseBetweenSteps,meansPlot.Figure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Fit the pipeline on training spectra", ...
        "Use a fixed predictor when perturbing new inputs to explain its output.");
    % @demo 2
    fitted=template.fit(X(train,:),y(train,:),Metadata=metadata);
    gateway=patworks.explain.PredictionGateway(fitted,Metadata=metadata);
    groups=arrayfun(@(first) first:first+9,1:10:60,'UniformOutput',false);
    names="band "+string((1:6).');
    % @end
    demoSupport.observe(options.PauseBetweenSteps, ...
        table(y(test(1:4)),fitted.predict(X(test(1:4),:),Metadata=metadata), ...
            VariableNames=["Reference","PLSPrediction"]));
    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Inspect what each explanation targets", ...
        "Compare grouped reliance, local attribution, and a prediction-effect curve for the same fitted model.");
    % @demo 3
    importance=patworks.explain.permutationImportance(gateway,X(test,:),y(test), ...
        Groups=groups,GroupNames=names,NumRepeats=5,Seed=17);
    background=X(train(1:12),:); query=X(test(1:4),:);
    local=patworks.explain.permutationShapley(gateway,query,background, ...
        Groups=groups,GroupNames=names,NumPermutations=16,Seed=18);
    truth=patworks.explain.permutationShapley(@(raw) 2+raw*beta,query,background, ...
        Groups=groups,GroupNames=names,NumPermutations=16,Seed=18);
    % @end
    analytical=zeros(4,6);
    for group=1:6
        columns=groups{group};
        analytical(:,group)=(query(:,columns)-mean(background(:,columns),1))*beta(columns);
    end
    pdp=patworks.explain.partialDependence(gateway,X(train(1:16),:),Feature=12,NumGridPoints=9);
    ale=patworks.explain.accumulatedLocalEffects(gateway,X(train(1:16),:),Feature=12,NumBins=8);
    optional=struct('Status',"not requested",'Importance',[]);
    svmIncluded=false;
    if options.IncludeSVM
        [available,reason]=patworks.compose.MatlabEstimator.isAvailable();
        if available
            svm=patworks.Pipeline({patworks.preprocessing.StandardScaler(), ...
                patworks.compose.MatlabEstimator(Method="svm", ...
                ModelOptions=struct('KernelFunction','linear'),Seed=19)});
            svm=svm.fit(X(train,:),y(train,:),Metadata=metadata);
            optional.Importance=patworks.explain.permutationImportance(svm,X(test,:),y(test), ...
                Metadata=metadata,Groups=groups,GroupNames=names,NumRepeats=3,Seed=17);
            optional.Status="passed"; svmIncluded=true;
        else
            optional.Status="skipped: "+reason;
        end
    end
    % Held-out grouped reliance and the signed local attribution of one query.
    globalFigure=patworks.explain.plotImportance(importance,Visible=options.Visible, ...
        Title="Held-out grouped RMSE degradation");
    localFigure=patworks.explain.plotImportance(local,SampleIndex=1,Visible=options.Visible, ...
        Title="Fitted PLS: signed local group values");
    effectFigure=effectsFigure(pdp,ale,axis(12),options.Visible);
    metrics=struct('CalibrationRows',numel(train),'HeldoutRows',numel(test), ...
        'HeldoutRMSE',patworks.metrics.rmse(y(test),gateway.predict(X(test,:))), ...
        'AnalyticalShapleyMaxError',max(abs(truth.Values-analytical),[],'all'), ...
        'LocalAccountingMaxError',max(abs(local.BaseValue+sum(local.Values,2)-local.Prediction)), ...
        'ImportanceGroups',numel(groups),'SVMIncluded',svmIncluded);
    result=demoSupport.result(mfilename,[meansPlot.Figure,globalFigure,localFigure,effectFigure],metrics, ...
        ['All explanations retain the fitted pipeline. Importance uses separate held-out responses. ' ...
        'A distinct known linear model independently checks exact group Shapley values; this does not assert the fitted PLS equals that truth. ' ...
        'The group game is empirical interventional, not conditional or causal. Singleton-channel effects ask a separate illustrative perturbation question and can create unrealistic spectra. ' ...
        'Error bars show permutation/path deviations, not confidence intervals.']);
    result.Model=fitted; result.Importance=importance; result.Local=local;
    result.AnalyticalTruth=truth; result.PDP=pdp; result.ALE=ale; result.OptionalSVM=optional;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
function fig=effectsFigure(pdp,ale,wavelength,visible)
    % Partial dependence and accumulated local effects of one raw channel.
    % No patworks.plot function draws effect curves, so this view is bespoke.
    [fig,ax]=patworks.plotting.setupFigure(FigSize=[8.6 5.0],Visible=visible);
    hold(ax,'on'); tab10=patworks.plotting.internal.colorMap('tab10');
    plot(ax,pdp.Grid,pdp.PartialDependence-mean(pdp.PartialDependence),'-','Color',tab10(1,:), ...
        'LineWidth',1.5,'DisplayName','Grid-centered PDP');
    plot(ax,ale.BinCenters,ale.Effects,'-o','Color',tab10(2,:),'LineWidth',1.5, ...
        'DisplayName','Count-centered ALE');
    patworks.plotting.internal.enableInteractiveLegend(legend(ax,'Location','best'));
    patworks.plot.internal.finish(ax,"Illustrative singleton-channel effects", ...
        sprintf("Raw channel 12 at %.0f nm  ·  16 calibration rows",wavelength), ...
        "Raw channel 12 signal","Centered response effect");
end
function restoreStream(stream,state)
    RandStream.setGlobalStream(stream); stream.State=state;
end
