function report = benchmarkSearchExecution(mode,options)
    %benchmarkSearchExecution - Profile and compare classification searches
    %   REPORT = benchmarkSearchExecution("baseline") profiles a warmed
    %   serial grid before implementation changes. "paired" compares the
    %   same candidates with class-path reuse and opt-in parallel search.
    %
    %   See also timeit, patworks.modelSelection.gridSearch
    arguments
        mode {mustBeMember(mode,["baseline","paired"])} = "paired"
        options.Samples (1,1) {mustBeNumeric,mustBeInteger,mustBePositive} = 48
        options.Variables (1,1) {mustBeNumeric,mustBeInteger,mustBePositive} = 128
        options.Tag {mustBeTextScalar} = ""
    end
    mode = string(mode);
    root = fileparts(fileparts(mfilename('fullpath')));
    addpath(root);
    maxNumCompThreads(6);
    stream = RandStream('mt19937ar','Seed',4401);
    n = double(options.Samples); p = double(options.Variables);
    latent = randn(stream,n,4);
    X = latent*randn(stream,4,p)+.08*randn(stream,n,p);
    y = 1+double(latent(:,1)>-.4)+double(latent(:,1)>.6);
    splits = patworks.modelSelection.makeSplits(n,Method="stratified", ...
        Labels=y,NumFolds=3,Seed=4402);
    candidates = patworks.modelSelection.parameterGrid( ...
        struct('Components',1:8,'Autoscale',[false true]));
    prefixes = struct('Autoscale',{false,true});
    serial = @() patworks.modelSelection.gridSearch(@pipeline,candidates,X,y, ...
        Splits=splits,Scoring="balancedAccuracy");
    serial();
    report = struct('Mode',mode,'Samples',n,'Variables',p, ...
        'Candidates',numel(candidates),'Folds',numel(splits), ...
        'Threads',maxNumCompThreads,'Release',version('-release'), ...
        'Protocol','Alternating warmed timeit estimates; pool startup excluded; host activity uncontrolled.');
    if mode=="baseline"
        report.SerialSeconds = timeit(serial);
        profile on;
        serial();
        profile off;
        info = profile('info');
        save(fullfile(root,'artifacts','search_execution_baseline_profile.mat'),'info');
        functions = info.FunctionTable;
        [~,order] = sort([functions.TotalTime],'descend');
        top = functions(order(1:min(12,numel(order))));
        report.ProfileFunctions = string({top.FunctionName});
        report.ProfileTotalSeconds = [top.TotalTime];
        report.ProfileCalls = [top.NumCalls];
    else
        path = @() patworks.modelSelection.plsdaPathSearch(@prefix,prefixes,1:8,X,y, ...
            Splits=splits,Scoring="balancedAccuracy");
        expected = serial(); actual = path();
        assert(isequal(expected.Results.MeanScore,actual.Results.MeanScore));
        assert(isequal(expected.BestCV.OutOfFoldPredictions,actual.BestCV.OutOfFoldPredictions));
        parallel = [];
        if license('test','Distrib_Computing_Toolbox')
            startedPool = tic;
            patworks.modelSelection.internal.candidatePool(numel(candidates),6);
            report.PoolSetupSeconds = toc(startedPool);
            parallel = @() patworks.modelSelection.gridSearch(@pipeline,candidates,X,y, ...
                Splits=splits,Scoring="balancedAccuracy",NJobs=6);
            first = parallel();
            assert(isequal(expected.Results.MeanScore,first.Results.MeanScore));
            report.ParallelExecution = first.Execution;
            report.ParallelSeconds = zeros(1,3);
        end
        report.SerialSeconds = zeros(1,3); report.PathSeconds = zeros(1,3);
        for round=1:3
            if mod(round,2)
                report.SerialSeconds(round) = timeit(serial);
                report.PathSeconds(round) = timeit(path);
                if ~isempty(parallel), report.ParallelSeconds(round) = timeit(parallel); end
            else
                if ~isempty(parallel), report.ParallelSeconds(round) = timeit(parallel); end
                report.PathSeconds(round) = timeit(path);
                report.SerialSeconds(round) = timeit(serial);
            end
        end
        report.SerialMedian = median(report.SerialSeconds);
        report.PathMedian = median(report.PathSeconds);
        report.PathSpeedup = report.SerialMedian/report.PathMedian;
        report.PathWork = actual.Work;
        report.PredictionsEqual = true;
        if ~isempty(parallel)
            report.ParallelMedian = median(report.ParallelSeconds);
            report.ParallelSpeedup = report.SerialMedian/report.ParallelMedian;
        end
    end
    tag = string(options.Tag);
    if tag~="", tag = "_"+tag; end
    destination = fullfile(root,'artifacts','search_execution_'+mode+tag+'.json');
    file = fopen(destination,'w'); cleanup = onCleanup(@() fclose(file)); %#ok<NASGU>
    fprintf(file,'%s',jsonencode(report,PrettyPrint=true));
    disp(report);
end

function result = prefix(settings)
    result = patworks.preprocessing.StandardScaler(WithStd=settings.Autoscale);
end

function result = pipeline(settings)
    result = patworks.Pipeline({prefix(settings), ...
        patworks.classification.PLSDA(NumComponents=settings.Components)});
end
