function report=verifyNativeModelPools()
    %verifyNativeModelPools - Check native models on isolated process workers
    %   REPORT = verifyNativeModelPools starts a temporary two-process pool
    %   in a fresh MATLAB session, verifies worker source paths and runs
    %   the native Parallel-tagged tests. The pool is closed on return.
    %   Existing pools are never replaced and cluster profiles are unchanged.
    %
    %   Thread-pool tests are exercised separately by verifyNativeModels.
    %   Reports and JUnit results remain under artifacts/native_models.
    %
    %   See also verifyNativeModels, parfevalOnAll, parpool
    root=fileparts(fileparts(mfilename('fullpath')));
    assert(exist('gcp','file')==2 && license('test','Distrib_Computing_Toolbox'), ...
        'patworks:nativeValidation:PCT','Process verification requires PCT.');
    assert(isempty(gcp('nocreate')),'patworks:nativeValidation:ExistingPool', ...
        'Use a fresh batch session without an existing pool.');
    originalPath=path;cleanup=onCleanup(@()path(originalPath)); %#ok<NASGU>
    addpath(root,fullfile(root,'tests'),fullfile(root,'tools'));
    started=tic;pool=parpool('Processes',patworks.internal.parallelWorkerLimit());setupSeconds=toc(started);
    poolCleanup=onCleanup(@()delete(pool)); %#ok<NASGU>
    setup=parfevalOnAll(pool,@addpath,0,root);fetchOutputs(setup);
    identity=fetchOutputs(parfeval(pool,@workerIdentity,1));
    assert(identity.TaskPresent && identity.WorkerPresent && ...
        startsWith(lower(string(identity.Source)),lower(string(root)+filesep)), ...
        'patworks:nativeValidation:Worker','Process workers must resolve current native source.');
    files="tests/"+["NativeMixturesTest.m","NativeClassifiersTest.m", ...
        "NativeEmbeddingsTest.m","NativeModelIntegrationTest.m", ...
        "NativeMLPCATest.m","NativeRobustModelsTest.m"];
    pieces=cell(1,numel(files));
    for index=1:numel(files)
        pieces{index}=matlab.unittest.TestSuite.fromFile(fullfile(root,files(index)));
    end
    suite=[pieces{:}];suite=suite.selectIf(matlab.unittest.selectors.HasTag('Parallel'));
    folder=fullfile(root,'artifacts','native_models','process-pool');
    if ~isfolder(folder),mkdir(folder);end
    runner=matlab.unittest.TestRunner.withTextOutput;
    runner.addPlugin(matlab.unittest.plugins.XMLPlugin.producingJUnitFormat(fullfile(folder,'tests.xml')));
    results=runner.run(suite);
    report=struct('Passed',nnz([results.Passed]),'Failed',nnz([results.Failed]), ...
        'Incomplete',nnz([results.Incomplete]),'PoolType',string(class(pool)), ...
        'Workers',pool.NumWorkers,'PoolSetupSeconds',setupSeconds, ...
        'WorkerEvidence',identity,'Names',string({results.Name}), ...
        'MATLABVersion',string(version));
    writelines(string(jsonencode(report,PrettyPrint=true)),fullfile(folder,'summary.json'));
    assertSuccess(results);
end
function identity=workerIdentity()
    identity=struct('TaskPresent',~isempty(getCurrentTask()), ...
        'WorkerPresent',~isempty(getCurrentWorker()), ...
        'Source',string(which('patworks.regression.CLS')));
end
