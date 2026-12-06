function report=verifyR2026bAddonLifecycle(packageFile,options)
    %verifyR2026bAddonLifecycle - Verify temporary extracted-package use
    %   REPORT = verifyR2026bAddonLifecycle(FILE) verifies an actual native
    %   PATworks archive using its completed Python archive-verification
    %   report, extracts it under workspace artifacts, and registers that
    %   root using public R2026b package APIs with Temporary and InPlace.
    %
    %   Run in a fresh Windows R2026b batch. Existing packages with the
    %   target ID cause an error before installation. No version replacement,
    %   dependency installation, preference configuration, saved-path change
    %   or default installation-root override is requested.
    %
    %   REPORT = verifyR2026bAddonLifecycle(...,VerificationReport=P)
    %   selects the completed verifyPackage.py JSON report. Archive bytes
    %   must match its SHA256 before extraction or package registration.
    %
    %   The installed package root, public paths, bundled studies, native
    %   predictions and MAT persistence are checked. Only that contained
    %   package object is uninstalled; files and reports remain in artifacts.
    %   This checks extracted-package registration/path/code, rather than
    %   the archive installer's desktop preview or archive-unpack conversion.
    %
    %   See also mpminstall, mpmuninstall, mpmlist, matlab.mpm.Package
    arguments
        packageFile {mustBeTextScalar}
        options.VerificationReport {mustBeTextScalar}=""
    end
    if ~ispc || string(version('-release'))~="2026b"
        error('patworks:r2026bLifecycle:Release','Use a fresh Windows MATLAB R2026b session.');
    end
    workspace=canonical(fileparts(fileparts(mfilename('fullpath'))));
    artifactRoot=canonical(fullfile(workspace,'artifacts'));
    packageFile=canonical(packageFile);requireInside(canonical(fullfile(workspace,'release')),packageFile);
    verificationFile=string(options.VerificationReport);
    if verificationFile=="",verificationFile=fullfile(artifactRoot,'package_archive_verification.json');end
    verificationFile=canonical(verificationFile);requireInside(artifactRoot,verificationFile);
    verification=jsondecode(fileread(verificationFile));
    targetID="c34a7296-2a27-41f3-8e54-fa8f047b7224";
    if ~verification.Passed || ~verification.PayloadMatchesStage || ...
            ~verification.PayloadMatchesSource || string(verification.Identifier)~=targetID || ...
            string(verification.PackageName)~="patworks" || ...
            ~strcmpi(canonical(verification.Package),packageFile)
        error('patworks:r2026bLifecycle:Verification','Require the matching successful native archive verification report.');
    end
    archiveHash=fileHash(packageFile);
    if archiveHash~=string(verification.SHA256)
        error('patworks:r2026bLifecycle:ArchiveChanged','Archive bytes changed after verification.');
    end
    migrationRoot=canonical(fullfile(artifactRoot,'migration_r2026b'));requireInside(artifactRoot,migrationRoot);
    parent=fullfile(migrationRoot,'addon_lifecycle');
    if isfolder(parent)
        parent=canonical(parent);requireInside(migrationRoot,parent);
    else
        mkdir(parent);parent=canonical(parent);requireInside(migrationRoot,parent);
    end
    runRoot=string(tempname(parent));mkdir(runRoot);runRoot=canonical(runRoot);requireInside(parent,runRoot);
    writelines("Scratch-only temporary extracted PATworks package lifecycle.",fullfile(runRoot,'.patworks-r2026b-lifecycle'));
    originalPath=path;originalFolder=pwd;originalRNG=rng;
    originalStream=RandStream.getGlobalStream;originalStreamState=originalStream.State;
    originalFigures=findall(groot,'Type','figure');originalPreferences=string(prefdir);
    sessionCleanup=onCleanup(@()restoreSession(originalPath,originalFolder, ...
        originalStream,originalStreamState,originalFigures)); %#ok<NASGU>
    cd(runRoot);restoredefaultpath;
    if ~isempty(which('patworks.Pipeline'))
        error('patworks:r2026bLifecycle:FreshSession','A PATworks definition remains visible; start a fresh batch session.');
    end
    baselinePath=path;before=packageSnapshot();
    if ~isempty(mpmlist(ID=targetID))
        error('patworks:r2026bLifecycle:PreexistingPackage','The target package is already installed; no replacement is permitted.');
    end
    extracted=fullfile(runRoot,'extracted');unzip(packageFile,extracted);
    payload=canonical(fullfile(extracted,'fsroot'));requireInside(runRoot,payload);
    definitionFile=fullfile(payload,'resources','mpackage.json');
    if ~isfile(definitionFile)
        error('patworks:r2026bLifecycle:Definition','The verified R2026b package definition is missing.');
    end
    definition=matlab.mpm.Package(payload);
    if ~isscalar(definition) || string(definition.Name)~="patworks" || ...
            string(definition.ID)~=targetID || string(definition.Version)~=string(verification.Version) || ...
            ~strcmpi(canonical(definition.PackageRoot),payload) || ~isempty(definition.Dependencies)
        error('patworks:r2026bLifecycle:Identity','The extracted public package definition differs from the verified native archive.');
    end
    if ~isempty(mpmlist(ID=targetID))
        error('patworks:r2026bLifecycle:ReadRegistered','Reading a definition unexpectedly registered the target.');
    end
    % DryRun exercises archive recognition without installing into its
    % default destination. Actual registration below uses the scratch root.
    mpminstall(packageFile,Temporary=true,DryRun=true,Prompt=false, ...
        InstallDependencies=false,AllowVersionReplacement=false);
    if ~isequal(before,packageSnapshot()) || ~strcmp(path,baselinePath)
        error('patworks:r2026bLifecycle:DryRunMutation','DryRun changed the package catalog or MATLAB path.');
    end
    installed=[]; %#ok<NASGU>
    cleanupVersion=string(verification.Version);
    installCleanup=onCleanup(@()cleanupInstallation(payload,targetID,cleanupVersion)); %#ok<NASGU>
    installed=mpminstall(payload,Temporary=true,InPlace=true,Editable=false, ...
        Prompt=false,InstallDependencies=false,AllowVersionReplacement=false);
    requireScratchPackage(installed,payload,targetID,string(verification.Version));
    registered=mpmlist(ID=targetID);
    requireScratchPackage(registered,payload,targetID,string(verification.Version));
    if installed.Editable
        error('patworks:r2026bLifecycle:Editable','Lifecycle validation must not request editable package metadata.');
    end
    publicPaths=[payload;fullfile(payload,'examples');fullfile(payload,'examples','learn')];
    entries=string(strsplit(path,pathsep)).';
    actual=entries(strcmpi(entries,payload) | startsWith(entries,payload+filesep,IgnoreCase=true));
    if ~isequal(sort(lower(actual)),sort(lower(publicPaths)))
        error('patworks:r2026bLifecycle:Paths','Only the package root, examples and Learn folders should be installed on the path.');
    end
    sources=checkSources(payload);
    metrics=nativeSmoke(payload,runRoot);
    requireScratchPackage(installed,payload,targetID,string(verification.Version));
    mpmuninstall(installed,Prompt=false,KeepUnusedDependencies=true,Delete=false);
    installed=[]; %#ok<NASGU>
    if ~isempty(mpmlist(ID=targetID))
        error('patworks:r2026bLifecycle:StillInstalled','The temporary target remains registered after uninstall.');
    end
    entries=string(strsplit(path,pathsep));
    if any(strcmpi(entries,payload) | startsWith(entries,payload+filesep,IgnoreCase=true))
        error('patworks:r2026bLifecycle:PathRemains','The temporary package root remains on the MATLAB path.');
    end
    after=packageSnapshot();
    if ~isequal(before,after) || ~strcmp(path,baselinePath)
        error('patworks:r2026bLifecycle:ExternalState','The unrelated package catalog or factory MATLAB path changed.');
    end
    if ~isequal(rng,originalRNG) || ~isequal(RandStream.getGlobalStream,originalStream) || ...
            ~isequal(findall(groot,'Type','figure'),originalFigures) || ...
            string(prefdir)~=originalPreferences || fileHash(packageFile)~=archiveHash
        error('patworks:r2026bLifecycle:SessionState','The archive, caller RNG, figures or preference location changed.');
    end
    report=struct('Passed',true,'Release',string(version('-release')), ...
        'MATLABVersion',string(version),'JavaAvailable',usejava('jvm'), ...
        'Package',packageFile,'ArchiveSHA256',archiveHash,'Identifier',targetID, ...
        'Version',string(verification.Version),'VerificationReport',verificationFile, ...
        'VerificationReportSHA256',fileHash(verificationFile),'RunRoot',runRoot, ...
        'ExtractedPackageRoot',payload,'PublicMatlabPaths',publicPaths, ...
        'Temporary',true,'InPlace',true,'Editable',false,'DependenciesInstalled',false, ...
        'AllowVersionReplacement',false,'RegisteredThenUninstalled',true, ...
        'UnrelatedPackageCatalogUnchanged',true,'FactoryPathRestored',true, ...
        'PackageFilesPreserved',isfolder(payload),'ArchiveUnchanged',true, ...
        'PreferenceLocationUnchanged',true,'PreferenceSettingsConfigured',false, ...
        'DefaultInstallationRootsConfigured',false,'SavedPathWritten',false, ...
        'CallerRandomStreamPreserved',true,'CallerFiguresPreserved',true, ...
        'ResolvedSources',sources,'Metrics',metrics,'ReportFile',fullfile(runRoot,'lifecycle_report.json'), ...
        'Scope',"Public R2026b archive DryRun plus temporary in-place registration, packaged paths/code/data/MAT persistence and uninstall of the extracted verified payload. No default archive installation, desktop preview rendering or archive-unpack UI conversion is claimed.");
    writelines(string(jsonencode(report,PrettyPrint=true)),report.ReportFile);
    fprintf('Temporary extracted-package lifecycle passed: %s\n',report.ReportFile);

end
function cleanupInstallation(payload,targetID,expectedVersion)
    % Captured argument values avoid a nested shared-workspace cleanup cycle.
    % The target ID was absent before this helper. Never uninstall another
    % root, even if an unrelated process registered that ID meanwhile.
    current=mpmlist(ID=targetID);
    if isempty(current),return;end
    requireScratchPackage(current,payload,targetID,expectedVersion);
    mpmuninstall(current,Prompt=false,KeepUnusedDependencies=true,Delete=false);
end
function paths=checkSources(payload)
    names=["patworks.Pipeline","patworks.datasets.loadStudy", ...
        "patworks.regression.CLS","patworks.multiway.NPLS","patworks.multiway.MLPCA", ...
        "patworks.decomposition.RobustPCA","patworks.regression.RobustPLS"];
    paths=strings(size(names));
    for index=1:numel(names)
        paths(index)=string(which(names(index)));
        if paths(index)=="",error('patworks:r2026bLifecycle:MissingSource','Packaged source %s is unavailable.',names(index));end
        requireInside(payload,canonical(paths(index)));
    end
    if ~isempty(which('pls'))
        error('patworks:r2026bLifecycle:ExternalEngine','External or retired engines remain callable on the isolated package path.');
    end
end
function metrics=nativeSmoke(payload,runRoot)
    names=["beer","iris","corn","dorrit"];
    hashes=strings(1,numel(names));
    for index=1:numel(names)
        data=patworks.datasets.loadStudy(names(index));
        requireInside(payload,canonical(data.SourceFile));hashes(index)=data.ResourceSHA256;
        if fileHash(data.SourceFile)~=data.ResourceSHA256
            error('patworks:r2026bLifecycle:StudyHash','A bundled study resource differs from its catalog SHA256.');
        end
    end
    beer=patworks.datasets.loadStudy("beer");iris=patworks.datasets.loadStudy("iris");
    assert(isequal(size(beer.X),[40 926]) && isequal(size(beer.XTest),[20 926]) && ...
        isequal(beer.XAxis,400:2:2250) && abs(beer.y(1)-4.23)<1e-8 && ...
        iris.X(35,4)==.2 && iris.X(38,2)==3.6, ...
        'patworks:r2026bLifecycle:Studies','Independent public-study pins do not match.');
    t=(-5:6)';pattern=[1;2;-.5;3]*[2 -.3 1];query=[1.3;5.1;-2];
    tensor=pattern.*reshape(t,1,1,[])+.7;
    future=pattern.*reshape(query,1,1,[])+.7;
    expected=[2*query+3,-.4*query+7];
    fitted=patworks.multiway.NPLS(NumComponents=1,FeatureShape=[4 3],SampleMode=3).fit(tensor,[2*t+3,-.4*t+7]);
    prediction=fitted.predict(future);errorNPLS=max(abs(prediction-expected),[],'all');
    one=fitted.predict(future(:,:,1));
    file=fullfile(runRoot,'native_model_roundtrip.mat');save(file,'fitted');loaded=load(file,'fitted');
    persistenceError=max(abs(loaded.fitted.predict(future)-prediction),[],'all');
    X=[2*t,sin(t),cos(t)];[U,S,V]=svd(X,'econ');
    mlpca=patworks.multiway.MLPCA(NumComponents=1,NJobs=1).fit(X,StandardDeviations=ones(size(X)));
    mlpcaError=max(abs(mlpca.reconstruct()-U(:,1)*S(1,1)*V(:,1)'),[],'all');
    angles=(0:31)'*2*pi/32;predictors=[cos(angles),sin(angles)];
    targets=3+predictors*[2;-1];
    robust=patworks.regression.RobustPLS(NumComponents=2,Alpha=1,NumTrials=20).fit(predictors,targets);
    queryRows=[1 2;-.2 .3;2 -.7];robustExpected=3+queryRows*[2;-1];
    robustError=max(abs(robust.predict(queryRows)-robustExpected));
    pcaData=[2*cos(angles),sin(angles),.1*cos(2*angles)]+[3 -2 1];
    robustPCA=patworks.decomposition.RobustPCA(NumComponents=2,Alpha=1,NumTrials=20).fit(pcaData);
    pcaError=norm(robustPCA.XLoadings*robustPCA.XLoadings'-diag([1 1 0]),'fro');
    spectra=[1 0 1 2;0 1 2 0];concentrations=[.2 .8;.4 .6;.8 .2];
    cls=patworks.regression.CLS(PureSpectra=spectra,Algorithm="cnnls",NJobs=1).fit(concentrations*spectra);
    clsError=max(abs(cls.predict(concentrations*spectra)-concentrations),[],'all');
    assert(max([errorNPLS,persistenceError,mlpcaError,robustError,pcaError,clsError, ...
        max(abs(one-expected(1,:)))])<1e-9, ...
        'patworks:r2026bLifecycle:Numerics','An independent packaged native-model smoke check failed.');
    metrics=struct('BundledStudyCount',numel(names),'StudyResourceSHA256',hashes, ...
        'BeerCalibrationRows',40,'BeerTestRows',20,'NPLSHeldoutMaxError',errorNPLS, ...
        'NPLSSingleTensorMaxError',max(abs(one-expected(1,:))), ...
        'NPLSPersistenceMaxError',persistenceError,'MLPCAIndependentSVDMaxError',mlpcaError, ...
        'RobustPLSAnalyticalMaxError',robustError,'RobustPCAProjectorError',pcaError, ...
        'CLSKnownMixtureMaxError',clsError);
end
function snapshot=packageSnapshot()
    packages=mpmlist;snapshot=strings(numel(packages),1);
    for index=1:numel(packages)
        package=packages(index);
        snapshot(index)=strjoin([string(package.Name),string(package.Version), ...
            string(package.ID),string(package.PackageRoot),string(package.Editable), ...
            string(package.DirectlyInstalled)],"|");
    end
    snapshot=sort(snapshot);
end
function requireScratchPackage(package,payload,id,version)
    if ~isscalar(package) || string(package.ID)~=id || string(package.Version)~=version || ...
            string(package.Name)~="patworks" || ~strcmpi(canonical(package.PackageRoot),payload)
        error('patworks:r2026bLifecycle:UnsafeTarget','Refuse an install/uninstall target outside the exact scratch package root.');
    end
end
function value=canonical(value)
    value=string(resolveFilePath(string(value),ResolveSymbolicLinks=true));
    if ~isscalar(value) || ismissing(value)
        error('patworks:r2026bLifecycle:Path','A required existing path could not be resolved.');
    end
end
function requireInside(parent,child)
    if ~startsWith(lower(string(child)),lower(string(parent)+filesep))
        error('patworks:r2026bLifecycle:UnsafePath','A validation path escapes its approved workspace artifact root.');
    end
end
function value=fileHash(file)
    stream=System.IO.File.OpenRead(char(file));streamCleanup=onCleanup(@()stream.Dispose()); %#ok<NASGU>
    algorithm=System.Security.Cryptography.SHA256.Create();
    hashCleanup=onCleanup(@()algorithm.Dispose()); %#ok<NASGU>
    bytes=uint8(algorithm.ComputeHash(stream));
    value=string(lower(reshape(dec2hex(bytes(:),2).',1,[])));
end
function restoreSession(searchPath,folder,stream,state,figures)
    created=setdiff(findall(groot,'Type','figure'),figures);delete(created);
    RandStream.setGlobalStream(stream);stream.State=state;cd(folder);path(searchPath);
end
