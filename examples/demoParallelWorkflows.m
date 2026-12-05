function result=demoParallelWorkflows(options)
    %demoParallelWorkflows - Verify automatic spectral search execution
    %   RESULT = demoParallelWorkflows compares serial, default automatic
    %   and, with PCT, explicitly requested six-worker iPLS and nested CV.
    %   Optional MATLAB SVM regression/classification use the same folds
    %   and complete fitted preprocessing pipelines in every execution mode.
    %
    %   RESULT = demoParallelWorkflows(Visible="off") creates an exportable
    %   figure. An explicit six-worker request can start a thread pool;
    %   existing pools are reused without resizing or deletion. Small auto
    %   workloads can remain serial. No elapsed time is a speed claim.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.modelSelection.intervalPLSSearch,
    %       patworks.modelSelection.nestedValidate, benchmarkParallel060
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})}=demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Verify automatic spectral search execution", ...
        "Keep identical calibration folds and estimator settings while varying how fits are scheduled.");
    caller=RandStream.getGlobalStream(); state=caller.State;
    cleanup=onCleanup(@() restoreStream(caller,state)); %#ok<NASGU>
    stream=RandStream('mt19937ar','Seed',6120);
    axisValues=linspace(900,1700,320);
    latent=randn(stream,120,3);
    basis=[exp(-((axisValues-1080)/35).^2); ...
        exp(-((axisValues-1470)/55).^2);(axisValues-1300)/800];
    X=latent*basis+.025*randn(stream,120,320);
    y=1.5*latent(:,1)+.3*latent(:,2)+.02*randn(stream,120,1);
    % @demo 1
    training=(1:90).'; test=(91:120).';
    splits=patworks.modelSelection.makeSplits(numel(training),NumFolds=3,Seed=6121);
    hasPCT=exist('gcp','file')==2 && license('test','Distrib_Computing_Toolbox');
    requests={1,"auto"}; modes=["Serial","Auto"];
    if hasPCT, requests{end+1}=6; modes(end+1)="Forced 6"; end
    % @end
    paths=cell(1,numel(requests)); nested=cell(1,numel(requests));
    predictions=zeros(numel(test),numel(requests)); scores=zeros(32,numel(requests));
    executions=cell(0,1); executionNames=strings(0,1);
    demoSupport.observe(options.PauseBetweenSteps,table(modes(:),VariableNames="RequestedExecutionMode"));
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Inspect backend and prediction agreement", ...
        "Compare predictions from serial, automatic, and requested parallel execution. Keep the performance evidence separate.");
    for mode=1:numel(requests)
        % @demo 2
        paths{mode}=patworks.modelSelection.intervalPLSSearch(X(training,:),y(training), ...
            Width=40,Components=1:4,Splits=splits, ...
            PreprocessingFactory=@(~) patworks.preprocessing.StandardScaler(WithStd=false), ...
            Metadata=struct('XAxis',axisValues),NJobs=requests{mode});
        scores(:,mode)=paths{mode}.Results.MeanScore;
        predictions(:,mode)=paths{mode}.BestEstimator.predict(X(test,:));
        assert(isequal(paths{1}.SelectedIndices,paths{mode}.SelectedIndices) && ...
            isequal(paths{1}.Work,paths{mode}.Work) && ...
            max(abs(scores(:,1)-scores(:,mode)))<1e-10 && ...
            max(abs(predictions(:,1)-predictions(:,mode)))<1e-10, ...
            'patworks:demo:ParallelAgreement','iPLS modes do not agree.');
        % @end
        executions{end+1,1}=paths{mode}.Execution; executionNames(end+1,1)="iPLS "+modes(mode); %#ok<AGROW>
        nested{mode}=patworks.modelSelection.nestedValidate(@selectPLS,X(training,:), ...
            y(training),OuterSplits=splits,NumInnerFolds=3,Seed=6122,NJobs=requests{mode});
        assert(max(abs(nested{1}.OutOfFoldPredictions-nested{mode}.OutOfFoldPredictions))<1e-10, ...
            'patworks:demo:ParallelAgreement','Nested validation modes do not agree.');
        executions{end+1,1}=nested{mode}.Execution; executionNames(end+1,1)="Nested "+modes(mode); %#ok<AGROW>
    end
    [statsAvailable,statsReason]=patworks.compose.MatlabEstimator.isAvailable();
    svm=struct('Available',statsAvailable,'Reason',statsReason,'AllPredictionsEqual',false);
    if statsAvailable
        for task=["regression","classification"]
            target=y(training); metric="rmse"; svmSplits=splits;
            if task=="classification"
                target="class"+string(1+double(latent(training,1)>0)); metric="balancedAccuracy";
                svmSplits=patworks.modelSelection.makeSplits(numel(training), ...
                    Method="stratified",Labels=target,NumFolds=3,Seed=6123);
            end
            expected=[];
            for mode=1:numel(requests)
                search=patworks.modelSelection.gridSearch(@(s) svmPipeline(s,task), ...
                    struct('Scale',{5,20},'Box',{1,4}),X(training,:),target, ...
                    Splits=svmSplits,Scoring=metric,NJobs=requests{mode});
                actual=search.BestEstimator.predict(X(test,:));
                if mode==1, expected=actual; expectedIndex=search.BestIndex; end
                matches=isequal(expected,actual);
                if isnumeric(actual), matches=max(abs(expected-actual))<1e-9; end
                assert(matches && search.BestIndex==expectedIndex, ...
                    'patworks:demo:ParallelAgreement','SVM modes do not agree.');
                executions{end+1,1}=search.Execution; %#ok<AGROW>
                executionNames(end+1,1)="SVM "+task+" "+modes(mode); %#ok<AGROW>
            end
        end
        svm.AllPredictionsEqual=true;
    end
    colors=patworks.plotting.internal.colorMap('tab10');
    fig=demoSupport.newFigure('Automatic execution preserves spectral workflows',Visible=options.Visible);
    fig.Position(3:4)=[13 8]; layout=tiledlayout(fig,2,2,'TileSpacing','compact','Padding','compact');
    ax=nexttile(layout); spectrumRows=1:10:90;
    continuous=patworks.plotting.internal.colorMap('viridis');
    colorRows=round(1+255*(y(spectrumRows)-min(y(spectrumRows)))/range(y(spectrumRows)));
    for index=1:numel(spectrumRows)
        plot(ax,axisValues,X(spectrumRows(index),:),Color=continuous(colorRows(index),:)); hold(ax,'on');
    end
    colormap(ax,continuous); clim(ax,[min(y(spectrumRows)) max(y(spectrumRows))]);
    cb=colorbar(ax); cb.Label.String='Generated response';
    xlabel(ax,'Generated spectral axis'); ylabel(ax,'Intensity');
    title(ax,'Calibration spectra; thirty test rows reserved');
    ax=nexttile(layout); hold(ax,'on');
    markers={'o-','x--','+:'};
    for mode=1:numel(requests)
        plot(ax,1:size(scores,1),scores(:,mode),markers{mode},Color=colors(mode,:));
    end
    xlabel(ax,'Interval/component candidate'); ylabel(ax,'Mean calibration split RMSE');
    legend(ax,cellstr(modes),Location='best'); title(ax,'Scores, selected raw interval and fit work agree');
    ax=nexttile(layout);
    display=patworks.plotting.PredictedVsActualPlot(y(test),predictions(:,2), ...
        ColorBy=y(test),ColorMode='continuous',Colormap='viridis',ColorbarLabel='Observed response');
    display.render(ax,Title='Fitted selected iPLS pipeline: independent test');
    ax=nexttile(layout); axis(ax,'off');
    details=strings(numel(executions),1);
    for index=1:numel(executions)
        execution=executions{index};
        details(index)=executionNames(index)+": "+execution.Backend+" / "+execution.Reason;
    end
    text(ax,0,.98,join(details,newline),Units='normalized',VerticalAlignment='top', ...
        Interpreter='none',FontSize=8.5);
    title(ax,'Actual plans; auto can choose serial for small work');
    sameRNG=isequal(RandStream.getGlobalStream(),caller) && isequal(caller.State,state);
    assert(sameRNG,'patworks:demo:RandomState','A workflow changed the caller random stream.');
    metrics=struct('CalibrationSamples',numel(training),'TestSamples',numel(test), ...
        'Variables',size(X,2),'Modes',modes,'ExecutionNames',executionNames, ...
        'Executions',{executions},'PCTAvailable',hasPCT,'SVM',svm, ...
        'AllNativeScoresPredictionsSelectionsAndWorkEqual',true, ...
        'NativePLSFitCalls',paths{1}.Work.PLSFitCalls, ...
        'HoldoutRMSE',patworks.metrics.rmse(y(test),predictions(:,2)), ...
        'NestedOuterRMSE',nested{2}.PooledScore,'CallerRNGHandleAndStatePreserved',sameRNG);
    result=demoSupport.result(mfilename,fig,metrics, ...
        ['Every mode reuses identical calibration folds and fits preprocessing inside those folds. ' ...
        'The separate thirty-row test is used only after selecting and refitting iPLS. ' ...
        'Nested CV evaluates a full-spectrum PLS component grid, a different workflow from the displayed interval search. ' ...
        'PCT and Statistics engines are optional; forced-six-worker mode can start a thread pool. ' ...
        'Execution reports the actual backend. Use benchmarkParallel060 for repeated timings; this figure makes no speed claim.']);
    result.IntervalSearches=paths; result.NestedEvaluations=nested;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end

function result=selectPLS(X,y,splits,~)
    factory=@(s) patworks.Pipeline({patworks.preprocessing.StandardScaler(), ...
        patworks.regression.PLS(NumComponents=s.Components)});
    result=patworks.modelSelection.gridSearch(factory,struct('Components',{1,3,5}), ...
        X,y,Splits=splits,NJobs=1);
end

function model=svmPipeline(settings,task)
    estimator=patworks.compose.MatlabEstimator(Task=task,Method="svm",Seed=6124, ...
        ModelOptions=struct('KernelFunction','gaussian','KernelScale',settings.Scale, ...
        'BoxConstraint',settings.Box,'Standardize',false));
    model=patworks.Pipeline({patworks.preprocessing.StandardScaler(),estimator});
end

function restoreStream(stream,state)
    RandStream.setGlobalStream(stream); stream.State=state;
end
