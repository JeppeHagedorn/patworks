function report=verifyNativeModels(options)
    %verifyNativeModels - Verify native model mathematics and independence
    %   REPORT = verifyNativeModels runs the native algorithm and workflow
    %   tests. BasePath=true hides optional product and vendor functions
    %   before execution, exercising the serial base-MATLAB interfaces.
    %
    %   REPORT = verifyNativeModels(BasePath=false) retains the caller path
    %   and includes the optional parallel regression tests. Every test is
    %   discovered explicitly. Reports remain under artifacts/native_models.
    %   A simulated path restriction does not prove products are uninstalled.
    %
    %   See also runPATworksTests, matlab.unittest.TestRunner
    arguments
        options.BasePath (1,1) {mustBeA(options.BasePath,'logical')}=false
    end
    root=fileparts(fileparts(mfilename('fullpath')));
    oldPath=path;oldFolder=pwd;oldVisibility=get(groot,'DefaultFigureVisible');
    oldThreads=maxNumCompThreads;stream=RandStream.getGlobalStream();state=stream.State;
    figures=findall(groot,'Type','figure');
    cleanup=onCleanup(@() restoreCaller(oldPath,oldFolder,oldVisibility, ...
        oldThreads,stream,state,figures)); %#ok<NASGU>
    cd(root);removed=strings(0,1);label="current";
    if options.BasePath
        label="base-path";restoredefaultpath;
        entries=string(strsplit(path,pathsep));normalized=replace(entries,'\','/');
        prefixes=replace(string(matlabroot),'\','/')+ ...
            ["/toolbox/stats","/toolbox/optim","/toolbox/parallel", ...
             "/toolbox/distcomp","/toolbox/shared/statslib", ...
             "/toolbox/shared/optimlib"];
        remove=false(size(entries));
        for prefix=prefixes
            remove=remove | strcmpi(normalized,prefix) | ...
                startsWith(normalized,prefix+"/",IgnoreCase=true);
        end
        removed=entries(remove);path(strjoin(entries(~remove),pathsep));rehash path;
        unavailable=["fitcecoc","fitcsvm","pdist2","knnsearch","tsne", ...
            "fmincon","quadprog","gcp","pls","simca","mcr"];
        providers=arrayfun(@(name) string(which(name)),unavailable);
        assert(all(strlength(providers)==0), ...
            'patworks:nativeValidation:Isolation','An optional provider remains callable.');
    end
    addpath(root,fullfile(root,'tools'),fullfile(root,'tests'),fullfile(root,'examples'));
    set(groot,'DefaultFigureVisible','off');maxNumCompThreads(2);
    files="tests/"+["NativeMixturesTest.m","NativeClassifiersTest.m", ...
        "NativeEmbeddingsTest.m","NativeModelIntegrationTest.m", ...
        "NativeNumericalStressTest.m","NativeNPLSTest.m", ...
        "NativeMLPCATest.m","NativeRobustModelsTest.m", ...
        "MultiwayNumericCountsExpansionTest.m"];
    pieces=cell(1,numel(files));
    for index=1:numel(files)
        pieces{index}=matlab.unittest.TestSuite.fromFile(fullfile(root,files(index)));
    end
    suite=[pieces{:}];
    if options.BasePath
        suite=suite.selectIf(~matlab.unittest.selectors.HasTag('Parallel'));
    end
    folder=fullfile(root,'artifacts','native_models',label);
    if ~isfolder(folder),mkdir(folder);end
    runner=matlab.unittest.TestRunner.withTextOutput;
    runner.addPlugin(matlab.unittest.plugins.XMLPlugin.producingJUnitFormat( ...
        fullfile(folder,'tests.xml')));
    results=runner.run(suite);
    report=struct('Passed',nnz([results.Passed]),'Failed',nnz([results.Failed]), ...
        'Incomplete',nnz([results.Incomplete]),'TestCount',numel(results), ...
        'BasePath',options.BasePath,'MATLABVersion',string(version), ...
        'RemovedPaths',removed,'ParallelTestsSelected',~options.BasePath, ...
        'Isolation',"Callable-path restriction; physical product absence not asserted", ...
        'Names',string({results.Name}));
    writelines(string(jsonencode(report,PrettyPrint=true)),fullfile(folder,'summary.json'));
    assertSuccess(results);
end
function restoreCaller(searchPath,folder,visibility,threads,stream,state,figures)
    created=setdiff(findall(groot,'Type','figure'),figures);delete(created);
    set(groot,'DefaultFigureVisible',visibility);maxNumCompThreads(threads);
    RandStream.setGlobalStream(stream);stream.State=state;
    cd(folder);path(searchPath);
end
