function report=benchmarkPriorityWorkflows()
    %benchmarkPriorityWorkflows - Time bounded reference spectral explanations
    %   REPORT = benchmarkPriorityWorkflows uses TIMEIT at 250, 1000 and
    %   3000 variables. Data/model construction is excluded from timings.
    %   The measured explanation game has ten groups, not single channels.
    %
    %   See also timeit, patworks.explain.permutationImportance
    root=fileparts(fileparts(mfilename('fullpath')));
    original=RandStream.getGlobalStream(); state=original.State;
    cleanup=onCleanup(@() restoreStream(original,state)); %#ok<NASGU>
    shapes=[20 250;100 1000;1000 3000];
    results=repmat(struct('Samples',0,'Variables',0,'TrainingSamples',0, ...
        'FeatureGroups',10,'PFIRepeats',2,'PFIPredictionRows',0, ...
        'PFIPredictionCalls',0,'PFISeconds',0,'ShapleyPredictionRows',0, ...
        'ShapleyPredictionCalls',0,'ShapleySeconds',0,'ShapleyAccountingMaxError',0, ...
        'BatchCompareSeconds',0,'PredictionFitsDuringExplanation',0),3,1);
    for index=1:size(shapes,1)
        n=shapes(index,1); p=shapes(index,2); training=min(100,max(32,n));
        stream=RandStream('mt19937ar','Seed',620+index);
        Xtrain=randn(stream,training,p); X=randn(stream,n,p);
        ytrain=Xtrain(:,1)+.4*Xtrain(:,2)+.01*randn(stream,training,1);
        y=X(:,1)+.4*X(:,2);
        model=fit(patworks.Pipeline({patworks.preprocessing.StandardScaler(WithStd=false), ...
            patworks.regression.PLS(NumComponents=3,Scale=false)}),Xtrain,ytrain);
        boundaries=round(linspace(1,p+1,11)); groups=cell(10,1);
        for group=1:10, groups{group}=boundaries(group):boundaries(group+1)-1; end
        pfi=@() patworks.explain.permutationImportance(model,X,y, ...
            VariableGroups=groups,NumRepeats=2,MaxEvaluations=n*21,Seed=70);
        shapley=@() patworks.explain.permutationShapley(model,X(1:2,:),Xtrain(1:8,:), ...
            VariableGroups=groups,NumPermutations=4,MaxEvaluations=586,Seed=71);
        importance=pfi(); explanation=shapley();
        accounting=max(abs(explanation.BaseValue+sum(explanation.Values,2)-explanation.Prediction));
        assert(importance.Work.PredictionRows==n*21 && explanation.Work.PredictionRows==586, ...
            'patworks:benchmark:Work','Predicted-row accounting differs from the declared workloads.');
        assert(accounting<1e-8 && importance.Work.Fits==0 && explanation.Work.Fits==0, ...
            'patworks:benchmark:Math','Explanation validity must pass before timing.');
        monitor=fit(patworks.monitoring.BatchMonitor(NumComponents=3),Xtrain);
        row=results(index); row.Samples=n; row.Variables=p; row.TrainingSamples=training;
        row.PFIPredictionRows=importance.Work.PredictionRows;
        row.PFIPredictionCalls=importance.Work.PredictionCalls;
        row.ShapleyPredictionRows=explanation.Work.PredictionRows;
        row.ShapleyPredictionCalls=explanation.Work.PredictionCalls;
        row.ShapleyAccountingMaxError=accounting;
        row.PFISeconds=timeit(pfi,1); row.ShapleySeconds=timeit(shapley,1);
        row.BatchCompareSeconds=timeit(@() monitor.compare(X),1);
        results(index)=row;
    end
    report=struct('Passed',true,'Version',"0.5.0",'MATLABVersion',string(version), ...
        'DateUTC',string(datetime('now',TimeZone='UTC')), ...
        'TimingMethod',"timeit warmup/repeated estimates; input and fitted-model construction excluded", ...
        'Scope',"Synthetic fitted centered PLS3 predictions and fixed-reference PCA monitoring; timing estimates, not confidence bounds or a library-wide speed claim", ...
        'Grouping',"Ten joint raw-column groups. This is a different question from per-wavelength attribution.", ...
        'ShapleyWorkload',"Two query rows, eight background rows, ten groups, four permutation paths", ...
        'Results',results);
    folder=fullfile(root,'artifacts'); if ~isfolder(folder), mkdir(folder); end
    file=fopen(fullfile(folder,'priority_benchmark.json'),'w','n','UTF-8');
    assert(file>=0,'patworks:benchmark:Report','Cannot write benchmark report.');
    closeFile=onCleanup(@() fclose(file)); %#ok<NASGU>
    fprintf(file,'%s\n',jsonencode(report,PrettyPrint=true));
    disp(results);
end
function restoreStream(stream,state)
    RandStream.setGlobalStream(stream); stream.State=state;
end
