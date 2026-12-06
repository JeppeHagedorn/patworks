function report=verifyR2026bNativePools(options)
    %verifyR2026bNativePools - Verify native fits on clean thread/process pools
    %   REPORT = verifyR2026bNativePools runs bounded generated-data checks
    %   from a default MATLAB path plus the current PATworks root/tools.
    %   ROBPCA, RSIMPLS, uncertainty-weighted MLPCA, higher-order NPLS and
    %   VSN are compared with serial references on temporary six-worker
    %   thread and process pools. Existing pools cause a precondition error.
    %
    %   REPORT = verifyR2026bNativePools(OutputFolder=F) writes JSON evidence
    %   below F. Without PCT, serial and automatic-fallback checks still run
    %   and pool checks are explicitly marked skipped. This does not emulate
    %   a missing product when PCT is actually installed.
    %
    %   Fits inside an outer PARFOR request NJobs=6 where supported and must
    %   report serial nested execution. Parallel CV also compares held-out
    %   RobustPLS/NPLS predictions. Paths and caller random state are restored.
    %   Runtime measurements are gate durations, not performance benchmarks.
    %
    %   See also verifyNativeModelPools, parpool
    arguments
        options.OutputFolder {mustBeTextScalar}=""
    end
    root=fileparts(fileparts(mfilename('fullpath')));toolFolder=fullfile(root,'tools');
    oldPath=path;oldStream=RandStream.getGlobalStream();oldState=oldStream.State;
    callerCleanup=onCleanup(@()restoreCaller(oldPath,oldStream,oldState));
    restoredefaultpath;addpath(root,toolFolder);
    hasPCT=exist('gcp','file')==2 && license('test','Distrib_Computing_Toolbox');
    if hasPCT
        assert(isempty(gcp('nocreate')),'patworks:r2026b:ExistingPool', ...
            'Run this gate in a fresh batch session without an existing pool.');
    end
    folder=string(options.OutputFolder);
    if strlength(folder)==0,folder=fullfile(root,'artifacts','migration_r2026b','native_pools');end
    if ~isfolder(folder),mkdir(folder);end
    clientIdentity=sourceIdentity(root);
    fixture=fixtures();started=tic;serial=workflow(fixture,1,root);
    serialSeconds=toc(started);
    automatic=workflow(fixture,"auto",root);
    automaticDifference=compareWorkflow(serial,automatic);
    assertSerial(automatic.Execution);
    if hasPCT
        assert(isempty(gcp('nocreate')),'patworks:r2026b:UnexpectedPool', ...
            'Small automatic native workloads must not open a pool.');
    end
    serialCV=cvReferences(fixture,1);
    report=struct('MATLABVersion',string(version),'Release',string(version('-release')), ...
        'JVMAvailable',usejava('jvm'),'ClientSource',clientIdentity, ...
        'ParallelComputingToolboxAvailable',logical(hasPCT), ...
        'SerialReferenceSeconds',serialSeconds,'SerialExecution',serial.Execution, ...
        'AutomaticDifference',automaticDifference,'AutomaticExecution',automatic.Execution, ...
        'MissingPCTScenarioExercised',~hasPCT,'PoolChecksSkipped',~hasPCT, ...
        'Pools',{{}},'Passed',false,'CallerPathAndRNGRestored',false);
    if hasPCT
        report.Pools={poolGate("Threads",fixture,serial,serialCV,root), ...
            poolGate("Processes",fixture,serial,serialCV,root)};
    end
    report.Passed=true;
    clear callerCleanup
    assert(strcmp(path,oldPath) && isequal(RandStream.getGlobalStream(),oldStream) && ...
        isequal(oldStream.State,oldState),'patworks:r2026b:CallerState', ...
        'The developer gate must restore the caller path and random stream.');
    report.CallerPathAndRNGRestored=true;
    writelines(string(jsonencode(report,PrettyPrint=true)),fullfile(folder,'summary.json'));
end

function result=poolGate(kind,fixture,serial,serialCV,root)
    started=tic;pool=parpool(char(kind),patworks.internal.parallelWorkerLimit());setupSeconds=toc(started);
    poolCleanup=onCleanup(@()delete(pool)); %#ok<NASGU>
    if kind=="Processes"
        setup=parfevalOnAll(pool,@prepareProcess,1,root);workerSources=fetchOutputs(setup);
    else
        setup=parfevalOnAll(pool,@sourceIdentity,1,root);workerSources=fetchOutputs(setup);
    end
    started=tic;
    direct=workflow(fixture,6,root);directDifference=compareWorkflow(serial,direct);
    assert(direct.Execution.MLPCAProject.Method=="parallel" && ...
        direct.Execution.VSNPairs.Method=="parallel",'patworks:r2026b:DirectParallel', ...
        'MLPCA projections and VSN couples must exercise actual parallel plans.');
    % Only explicit data/root values are broadcast. The local worker function
    % cannot capture the client cleanup objects or any shared parent workspace.
    values=cell(pool.NumWorkers,1);
    parfor task=1:numel(values)
        values{task}=workerWorkflow(fixture,root);
    end
    differences=cell(size(values));
    for task=1:numel(values)
        differences{task}=compareWorkflow(serial,values{task}.Values);
        assert(values{task}.IsWorker,'patworks:r2026b:Worker','Outer PARFOR must execute on workers.');
        assertSerial(values{task}.Values.Execution);
    end
    parallelCV=cvReferences(fixture,6);
    cvDifference=struct('RobustPLS',compareArray(serialCV.RobustPLS,parallelCV.RobustPLS,1e-9), ...
        'NPLS',compareArray(serialCV.NPLS,parallelCV.NPLS,1e-9));
    assert(parallelCV.RobustExecution.Backend=="parfor" && ...
        parallelCV.NPLSExecution.Backend=="parfor",'patworks:r2026b:ParallelCV', ...
        'Both supervised native workflows must exercise parallel CV.');
    for task=1:numel(parallelCV.RobustModels)
        assert(parallelCV.RobustModels{task}.Execution.Method=="serial" && ...
            parallelCV.NPLSModels{task}.Execution.Method=="serial", ...
            'patworks:r2026b:NestedCV','Each fitted CV model must use serial ordered updates.');
    end
    result=struct('Kind',kind,'PoolClass',string(class(pool)),'Workers',pool.NumWorkers, ...
        'SetupSeconds',setupSeconds,'GateSeconds',toc(started),'WorkerSources',{workerSources}, ...
        'DirectParallelDifference',directDifference,'DirectExecution',direct.Execution, ...
        'OuterParforDifferences',{differences},'OuterParforWorkerExecution',values{1}.Values.Execution, ...
        'ParallelCVDifference',cvDifference,'RobustCVExecution',parallelCV.RobustExecution, ...
        'NPLSCVExecution',parallelCV.NPLSExecution,'Passed',true);
end

function record=workerWorkflow(fixture,root)
    identity=sourceIdentity(root);
    values=workflow(fixture,6,root);
    record=struct('Source',identity,'IsWorker',patworks.internal.isParallelWorker(),'Values',values);
end

function result=workflow(f,nJobs,root)
    before=rng;beforePath=path;sourceIdentity(root);
    pca=fit(patworks.decomposition.RobustPCA(NumComponents=2,Alpha=1,NumTrials=30),f.RobustX);
    pls=fit(patworks.regression.RobustPLS(NumComponents=2,Alpha=1,NumTrials=30),f.RobustX(:,1:2),f.RobustY);
    npls=fit(patworks.multiway.NPLS(NumComponents=1,SampleMode=4, ...
        FeatureShape=[3 2 4],Seed=19,MaxIterations=40),f.TensorRows,f.TensorY);
    mlpca=fit(patworks.multiway.MLPCA(NumComponents=2,MaxIterations=4, ...
        Tolerance=1e-8,NJobs=nJobs),f.MLX,StandardDeviations=f.MLS);
    [mlScores,mlDetails]=transform(mlpca,f.MLQ,StandardDeviations=f.MLQS);
    vsn=fit(patworks.preprocessing.VSN(NumParameters=3,ResidualTolerance=1e-7, ...
        NumCouples=6,NumIterations=20,Seed=19,NJobs=nJobs),f.VSNX);
    assert(isequal(rng,before) && strcmp(path,beforePath),'patworks:r2026b:ModelState', ...
        'Native fitting must preserve the caller RNG and MATLAB path.');
    result=struct('PCA',reconstruct(pca,f.RobustQuery), ...
        'PLS',predict(pls,f.RobustQuery(:,1:2)), ...
        'NPLS',predict(npls,f.TensorQuery),'NPLSScores',transform(npls,f.TensorQuery), ...
        'MLPCA',mlpca.reconstruct(),'MLPCAScores',mlScores, ...
        'VSN',transform(vsn,f.VSNQuery),'VSNWeights',vsn.Weights, ...
        'Execution',struct('RobustPCA',pca.Execution,'RobustPLS',pls.Execution, ...
        'NPLS',npls.Execution,'MLPCAFit',mlpca.Execution,'MLPCAProject',mlDetails.Execution, ...
        'VSNCandidates',vsn.Execution.Candidates,'VSNPairs',vsn.Execution.Pairs));
end

function result=cvReferences(f,jobs)
    robust=patworks.regression.RobustPLS(NumComponents=2,Alpha=1,NumTrials=20);
    a=patworks.modelSelection.crossValidate(robust,f.RobustX(:,1:2),f.RobustY, ...
        FoldIDs=repmat((1:2)',24,1),NJobs=jobs,ReturnModels=true,Scoring="rmse");
    npls=patworks.multiway.NPLS(NumComponents=1,SampleMode=4,FeatureShape=[3 2 4],Seed=19,MaxIterations=40);
    b=patworks.modelSelection.crossValidate(npls,f.TensorRows,f.TensorY, ...
        FoldIDs=repmat((1:2)',12,1),NJobs=jobs,ReturnModels=true,Scoring="rmse");
    result=struct('RobustPLS',a.OutOfFoldPredictions,'NPLS',b.OutOfFoldPredictions, ...
        'RobustExecution',a.Execution,'NPLSExecution',b.Execution, ...
        'RobustModels',{a.FittedModels},'NPLSModels',{b.FittedModels});
end

function differences=compareWorkflow(reference,actual)
    names=["PCA","PLS","NPLS","NPLSScores","MLPCA","MLPCAScores","VSN","VSNWeights"];
    differences=struct();
    for name=names,differences.(name)=compareArray(reference.(name),actual.(name),2e-9);end
end

function maximum=compareArray(reference,actual,tolerance)
    assert(isequal(size(reference),size(actual)),'patworks:r2026b:ParityShape','Output shapes changed across execution modes.');
    maximum=max(abs(reference-actual),[],'all');
    assert(isfinite(maximum) && maximum<=tolerance*max(1,max(abs(reference),[],'all')), ...
        'patworks:r2026b:Parity','Native serial/parallel numerical parity failed.');
end

function assertSerial(execution)
    fields=fieldnames(execution);
    for index=1:numel(fields)
        assert(execution.(fields{index}).Method=="serial",'patworks:r2026b:NestedParallel', ...
            'Ordered model stages and work invoked on workers must stay serial.');
    end
end

function identity=prepareProcess(root)
    restoredefaultpath;addpath(root,fullfile(root,'tools'));
    identity=sourceIdentity(root);
end

function identity=sourceIdentity(root)
    classes=["patworks.decomposition.RobustPCA","patworks.regression.RobustPLS", ...
        "patworks.multiway.MLPCA","patworks.multiway.NPLS", ...
        "patworks.preprocessing.VSN"];
    sources=strings(size(classes));
    for index=1:numel(classes)
        sources(index)=string(which(classes(index)));
        assert(startsWith(lower(sources(index)),lower(string(root)+filesep)), ...
            'patworks:r2026b:Source','Each model must resolve from current PATworks source.');
    end
    provider=string(which('pls'));
    assert(strlength(provider)==0,'patworks:r2026b:VendorPath','The gate requires no legacy pls provider on the MATLAB path.');
    identity=struct('Classes',classes,'Sources',sources,'PLSProvider',provider,'JVMAvailable',usejava('jvm'));
end

function f=fixtures()
    angle=(0:47)'*2*pi/48;
    f.RobustX=[2*cos(angle),sin(angle),.2*cos(2*angle)]+[3 -5 2];
    f.RobustY=4+f.RobustX(:,1:2)*[2;-3]+.1*cos(2*angle);
    f.RobustQuery=[2 4 1;-3 1 .2;8 -6 5];
    t=(-11.5:11.5)'/4;pattern=reshape([1;2;-.5],3,1,1).* ...
        reshape([2;-.2],1,2,1).*reshape([1;-.4;2;3],1,1,4);
    rows=reshape(pattern,1,[]);offset=cos(1:24)/7;
    f.TensorRows=t*rows+offset;f.TensorY=[3*t+12,-t+4];
    f.TensorQuery=[-2.3;6.2]*rows+offset;
    row=(1:14)';f.MLX=sin(row*(1:5)/13)+cos(row*(1:5)/7)+.01*cos(row.^2*(1:5));
    f.MLS=.4+.03*row+.1*(1:5);f.MLQ=f.MLX(1:3,:)+.01;f.MLQS=f.MLS(1:3,:);
    axis=linspace(-1,1,30);shape=1+.8*exp(-((axis+.3)/.21).^2)+.3*cos(4*axis);
    levels=(1:8)';B=[ones(1,30);axis];
    f.VSNX=(.8+.05*levels)*shape+.03*sin(levels*(1:2))*B;
    f.VSNQuery=[1.17;1.42]*shape+[.12 .02;.08 -.03]*B;
end

function restoreCaller(originalPath,stream,state)
    path(originalPath);RandStream.setGlobalStream(stream);stream.State=state;
end
