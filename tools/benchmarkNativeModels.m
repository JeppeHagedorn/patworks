function report=benchmarkNativeModels(options)
    %benchmarkNativeModels - Measure native model fits and prediction
    %   REPORT = benchmarkNativeModels uses seeded generated data, warmup
    %   and TIMEIT. Input generation and fixture construction are outside
    %   the timed regions. Fits and prediction are timed separately.
    %
    %   REPORT = benchmarkNativeModels(Reference=true) also measures the
    %   optional MathWorks SVM adapter when callable. Model conventions differ;
    %   timings are workload measurements, not a numerical-parity claim.
    %   Exact embeddings report quality rather than coordinate agreement.
    %
    %   REPORT = benchmarkNativeModels(Name="before") records a named JSON
    %   report and profiling data under artifacts/native_models/benchmarks.
    %   Existing reports are not overwritten. Profiling precedes TIMEIT.
    %
    %   See also timeit, profile, verifyNativeModels
    arguments
        options.Name {mustBeTextScalar}="native"
        options.Reference (1,1) {mustBeA(options.Reference,'logical')}=true
        options.Profile (1,1) {mustBeA(options.Profile,'logical')}=true
        options.Names="all"
    end
    name=string(options.Name);
    if isempty(regexp(name,'^[A-Za-z0-9][A-Za-z0-9_-]*$','once'))
        error('patworks:benchmark:Name','Name must be a simple report identifier.');
    end
    root=fileparts(fileparts(mfilename('fullpath')));
    folder=fullfile(root,'artifacts','native_models','benchmarks');
    if ~isfolder(folder),mkdir(folder);end
    file=fullfile(folder,name+".json");
    assert(~isfile(file),'patworks:benchmark:ExistingReport','Choose a new benchmark report name.');
    stream=RandStream('mt19937ar','Seed',901);
    spectra=rand(stream,4,128);C=abs(randn(stream,96,4));Q=abs(randn(stream,512,4));
    mixtures=C*spectra+.001*randn(stream,96,128);
    future=Q*spectra+.001*randn(stream,512,128);
    X=randn(stream,96,16);Y=2+X*randn(stream,16,2)+.01*randn(stream,96,2);
    Xtest=randn(stream,512,16);
    labels=repelem(["a";"b";"c"],24);
    centers=[-3 0 1 1 0 -1;3 0 1 0 1 -1;0 4 -1 0 0 1];
    classes=centers(repelem((1:3).',24),:)+.25*randn(stream,72,6);
    classTest=classes+.02*randn(stream,size(classes));
    t=linspace(0,4*pi,90).';embedding=[cos(t) sin(t) t/4 .1*sin(3*t)];
    cases={ ...
        modelCase("CLS-ls",@()fit(patworks.regression.CLS(PureSpectra=spectra,Algorithm="ls",NJobs=1),mixtures),future), ...
        modelCase("CLS-cnnls",@()fit(patworks.regression.CLS(PureSpectra=spectra,Algorithm="cnnls",NJobs=1),mixtures),future), ...
        modelCase("MCR-fixed",@()fit(patworks.decomposition.MCR(NumComponents=4,InitialSpectra=spectra,KnownSpectra=spectra,NJobs=1),mixtures),future), ...
        modelCase("MLR",@()fit(patworks.regression.MLR(NJobs=1),X,Y),Xtest), ...
        modelCase("PCR",@()fit(patworks.regression.PCR(NumComponents=6,NJobs=1),X,Y),Xtest), ...
        modelCase("SIMCA",@()fit(patworks.classification.SIMCA(NumComponents=2,PredictionRule="mostprobable",NJobs=1),classes,labels),classTest), ...
        modelCase("SVMDA-linear",@()fit(patworks.classification.SVMDA(Kernel="linear",NJobs=1),classes,labels),classTest), ...
        modelCase("SVMDA-rbf",@()fit(patworks.classification.SVMDA(Kernel="rbf",NJobs=1),classes,labels),classTest), ...
        modelCase("UMAP",@()fit(patworks.decomposition.UMAP(NumNeighbors=10,MaxIterations=100,TransformEpochs=30,NJobs=1),embedding),embedding+.01), ...
        modelCase("TSNE",@()fit(patworks.decomposition.TSNE(Perplexity=8,MaxIterations=300,ExaggerationIterations=75,NJobs=1),embedding),embedding)};
    if options.Reference && exist('fitcecoc','file')==2 && license('test','Statistics_Toolbox')
        cases{end+1}=modelCase("matlab-SVMDA-linear",@()fit( ...
            patworks.compose.MatlabEstimator(Task="classification",Method="svm", ...
            ModelOptions=struct('KernelFunction','linear','Standardize',true, ...
            'BoxConstraint',1,'Coding','onevsone')),classes,labels),classTest);
    end
    selected=string(options.Names);
    if ~isscalar(selected) || selected~="all"
        names=cellfun(@(entry)entry.Name,cases);
        assert(isvector(selected) && ~isempty(selected) && all(ismember(selected,names)), ...
            'patworks:benchmark:Selection','Names must identify benchmark workloads.');
        cases=cases(ismember(names,selected));
    end
    records=cell(1,numel(cases));
    for index=1:numel(cases)
        entry=cases{index};model=entry.Fit();output=evaluate(model,entry.Future);
        if options.Profile
            profile clear;profile on;
            profiled=entry.Fit();evaluate(profiled,entry.Future);profile off;
            profiling=profile('info'); %#ok<NASGU>
            save(fullfile(folder,name+"_"+entry.Name+"_profile.mat"),'profiling');
        end
        fitSeconds=timeit(entry.Fit,1);
        predictSeconds=timeit(@()evaluate(model,entry.Future),1);
        record=struct('Name',entry.Name,'FitSeconds',fitSeconds, ...
            'PredictSeconds',predictSeconds,'PredictionRows',size(entry.Future,1), ...
            'PredictorVariables',size(entry.Future,2),'FiniteOutput',true);
        if isnumeric(output)
            assert(all(isfinite(output),'all'),'patworks:benchmark:Output','Nonfinite model output.');
        end
        if contains(entry.Name,"CLS") || contains(entry.Name,"MCR")
            record.ConcentrationRMSE=sqrt(mean((output-Q).^2,'all'));
            assert(record.ConcentrationRMSE<.01,'patworks:benchmark:Accuracy','Mixture check failed.');
        elseif contains(entry.Name,"SIMCA") || contains(entry.Name,"SVMDA")
            record.Accuracy=mean(string(output)==labels);
            assert(record.Accuracy>.95,'patworks:benchmark:Accuracy','Classifier check failed.');
        elseif entry.Name=="UMAP" || entry.Name=="TSNE"
            record.NeighborRecall=neighborRecall(embedding,model.Embedding,8);
            assert(record.NeighborRecall>.2,'patworks:benchmark:Embedding','Embedding quality check failed.');
        end
        record.Operation="calibrated model prediction";
        if entry.Name=="UMAP",record.Operation="fixed-reference new-row transform";end
        if entry.Name=="TSNE",record.Operation="stored training embedding retrieval; no out-of-sample prediction";end
        if isprop(model,'Converged'),record.Converged=model.Converged;end
        if startsWith(entry.Name,"SVMDA")
            assert(model.Converged,'patworks:benchmark:Convergence','SVM optimum was not reached.');
        end
        if isprop(model,'TerminationReason'),record.ConvergenceStatus=model.TerminationReason;end
        records{index}=record;
        fprintf('%s: fit %.6g s; prediction %.6g s\n',entry.Name,fitSeconds,predictSeconds);
        partial=struct('Complete',false,'Results',{records(1:index)});
        writelines(string(jsonencode(partial,PrettyPrint=true)),fullfile(folder,name+"_progress.json"));
    end
    report=struct('Complete',true,'MATLABVersion',string(version), ...
        'Threads',maxNumCompThreads,'Timing',"TIMEIT, data generation excluded; warmed fits and model predictions", ...
        'Scope',"Seeded generated moderate-sized serial workloads; no universal speedup or coordinate-parity claim", ...
        'Embeddings',"Exact-neighbor UMAP and exact t-SNE; complexity differs from approximate implementations", ...
        'Results',{records});
    writelines(string(jsonencode(report,PrettyPrint=true)),file);
end
function entry=modelCase(name,fitFcn,X)
    entry=struct('Name',name,'Fit',fitFcn,'Future',X);
end
function output=evaluate(model,X)
    if isa(model,'patworks.decomposition.UMAP') || isa(model,'patworks.decomposition.TSNE')
        output=model.transform(X);
    else
        output=model.predict(X);
    end
end
function value=neighborRecall(X,Y,count)
    A=max(0,sum(X.^2,2)+sum(X.^2,2).'-2*(X*X.'));
    B=max(0,sum(Y.^2,2)+sum(Y.^2,2).'-2*(Y*Y.'));
    A(1:size(A,1)+1:end)=Inf;B(1:size(B,1)+1:end)=Inf;
    [~,a]=sort(A,2);[~,b]=sort(B,2);
    overlap=zeros(size(X,1),1);
    for row=1:size(X,1),overlap(row)=nnz(ismember(a(row,1:count),b(row,1:count)));end
    value=mean(overlap)/count;
end
