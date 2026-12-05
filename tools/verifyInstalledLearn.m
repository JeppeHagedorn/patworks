function report=verifyInstalledLearn(packageRoot)
    %verifyInstalledLearn - Check Learn assets from an installed toolbox
    %   REPORT = verifyInstalledLearn(packageRoot) checks that all cataloged
    %   live sheets and their sources exist inside the supplied toolbox.
    %   It verifies the seven qualified lesson helpers and runs the native
    %   simulated-design live sheet using the installed public paths.
    %
    %   The caller verifies scratch add-on registration before this check.
    %   This developer helper neither installs nor uninstalls an add-on.
    %   Newly created figures are closed and caller state is restored.
    %
    %   See also verifyAddonLifecycle, run, matlab.addons.installedAddons
    arguments
        packageRoot {mustBeTextScalar}
    end
    packageRoot=canonical(packageRoot);
    if ~isfolder(packageRoot)
        error('patworks:installedLearn:MissingRoot', ...
            'The installed toolbox root must exist.');
    end
    originalPath=path; originalFolder=pwd;
    originalStream=RandStream.getGlobalStream(); originalState=originalStream.State;
    originalVisibility=get(groot,'DefaultFigureVisible');
    originalFigures=findall(groot,'Type','figure');
    cleanup=onCleanup(@() restoreCaller(originalPath,originalFolder, ...
        originalStream,originalState,originalVisibility,originalFigures)); %#ok<NASGU>
    pipelineSource=string(which('patworks.Pipeline'));
    requireContained(packageRoot,pipelineSource);
    catalogFile=fullfile(packageRoot,'docs','LEARN_CURRICULUM.json');
    if ~isfile(catalogFile)
        error('patworks:installedLearn:MissingCatalog', ...
            'The installed toolbox lacks the Learn curriculum catalog.');
    end
    catalog=jsondecode(fileread(catalogFile));
    names=[reshape(string(catalog.ExistingSheets),1,[]),string({catalog.Sheets.Name})];
    expectedTotal = numel(catalog.ExistingSheets) + catalog.NewSheetCount;
    assert(catalog.NewSheetCount==numel(catalog.Sheets) && numel(names)==expectedTotal && numel(unique(names))==expectedTotal, ...
        'patworks:installedLearn:Catalog','Expected all cataloged Learn sheets to be distinct and present.');
    liveFiles=fullfile(packageRoot,'examples','learn',names+".mlx");
    sourceFiles=fullfile(packageRoot,'examples','learn','source',names+".m");
    assert(all(isfile(liveFiles)) && all(isfile(sourceFiles)), ...
        'patworks:installedLearn:MissingLesson','An installed Learn companion is missing.');
    resolvedLiveFiles=strings(size(names));
    for index=1:numel(names)
        resolvedLiveFiles(index)=string(which(char(names(index))));
        requireContained(packageRoot,resolvedLiveFiles(index));
        assert(strcmpi(canonical(resolvedLiveFiles(index)),canonical(liveFiles(index))), ...
            'patworks:installedLearn:WrongLiveSource', ...
            'A public lesson name did not resolve to its installed MLX file.');
    end
    cleanNames=string({catalog.Sheets.Name});
    for index=1:numel(cleanNames)
        checkCleanLive(fullfile(packageRoot,'examples','learn',cleanNames(index)+".mlx"));
    end
    helperNames="patworks.internal.learn."+["styleFigures","restoreSession", ...
        "newFigure","beerRecipe","beerIntervalSearch","selectBeerSubsample"];
    helperFiles=strings(size(helperNames)); helperInputs=zeros(size(helperNames));
    for index=1:numel(helperNames)
        helperFiles(index)=string(which(char(helperNames(index))));
        requireContained(packageRoot,helperFiles(index));
        helperInputs(index)=nargin(str2func(char(helperNames(index))));
    end
    assert(isequal(helperInputs,[1 3 2 1 4 3 1]), ...
        'patworks:installedLearn:HelperSignature','Installed helper signatures differ.');
    entries=string(strsplit(path,pathsep));
    exampleRoot=string(fullfile(packageRoot,'examples'));
    learnRoot=string(fullfile(exampleRoot,'learn'));
    sourceRoot=string(fullfile(learnRoot,'source'));
    assert(any(strcmpi(entries,packageRoot)) && ...
        any(strcmpi(entries,exampleRoot)) && any(strcmpi(entries,learnRoot)), ...
        'patworks:installedLearn:PublicPath', ...
        'The root, public examples and Learn folders must be on the installed path.');
    assert(~any(strcmpi(entries,sourceRoot) | ...
        startsWith(entries,sourceRoot+filesep,IgnoreCase=ispc)), ...
        'patworks:installedLearn:SourcePath', ...
        'Readable source companions must remain off the installed path.');
    nativeLive=fullfile(packageRoot,'examples','learn','experimentalDesignPlanning.mlx');
    nativeResult=runNativeLive(nativeLive);
    assert(string(nativeResult.Status)=="passed" && ...
        string(nativeResult.Name)=="experimentalDesignPlanning", ...
        'patworks:installedLearn:NativeLive','The installed native live sheet did not finish.');
    assert(strcmp(path,originalPath) && strcmp(pwd,originalFolder) && ...
        isequal(RandStream.getGlobalStream(),originalStream) && ...
        isequal(originalStream.State,originalState) && all(isgraphics(originalFigures)), ...
        'patworks:installedLearn:CallerState','The installed live sheet changed caller state.');
    report=struct('Passed',true,'PackageRoot',string(packageRoot), ...
        'PipelineSource',pipelineSource,'LearnNames',names,'LiveFiles',liveFiles, ...
        'SourceFiles',sourceFiles,'ResolvedLiveFiles',resolvedLiveFiles, ...
        'LearnSheetCount',numel(names), ...
        'CleanNewLiveCount',numel(cleanNames),'QualifiedHelperNames',helperNames, ...
        'QualifiedHelperSources',helperFiles,'QualifiedHelperCount',numel(helperNames), ...
        'ExampleFoldersOnDefaultPath',true,'LearnFolderOnDefaultPath',true, ...
        'SourceCompanionsOnDefaultPath',false,'NativeLiveFile',string(nativeLive), ...
        'NativeLiveName',string(nativeResult.Name),'NativeLiveStatus',string(nativeResult.Status), ...
        'NativeLiveMetrics',nativeResult.Metrics,'NativeLiveExecution',"run actual installed MLX; no readable source executed first");
end

function result=runNativeLive(file)
    %runNativeLive - Execute only the actual installed live document
    run(char(file));
    assert(exist('learnResult','var')==1,'patworks:installedLearn:MissingResult', ...
        'The installed native live sheet must create learnResult.');
    result=learnResult;
end

function checkCleanLive(file)
    buildSupport.liveOutputs(file,0,true);
end

function result=canonical(value)
    result=char(patworks.internal.canonicalPath(value));
end

function requireContained(root,file)
    %requireContained - Reject missing or externally resolved providers
    assert(strlength(string(file))>0 && isfile(file), ...
        'patworks:installedLearn:MissingHelper','An installed provider did not resolve.');
    normalized=string(canonical(file)); prefix=string(canonical(root))+filesep;
    assert(startsWith(normalized,prefix,IgnoreCase=ispc), ...
        'patworks:installedLearn:WrongSource','A provider resolved outside the installed toolbox.');
end

function restoreCaller(searchPath,folder,stream,state,visibility,figures)
    %restoreCaller - Restore only this verification's caller state
    created=setdiff(findall(groot,'Type','figure'),figures);
    if ~isempty(created), delete(created); end
    path(searchPath); cd(folder);
    RandStream.setGlobalStream(stream); stream.State=state;
    set(groot,'DefaultFigureVisible',visibility);
end
