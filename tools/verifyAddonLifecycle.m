function report = verifyAddonLifecycle(previousPackage,currentPackage,options)
    %verifyAddonLifecycle - Verify installation and upgrade in scratch roots
    %   REPORT = verifyAddonLifecycle(OLD,NEW) installs the old preview,
    %   overwrites it with the new archive, runs installed GettingStarted,
    %   and uninstalls the result. Both archives must belong to this
    %   workspace and carry the expected PATworks identifier.
    %
    %   Run in a fresh R2024b batch with MATLAB_PREFDIR set to a unique
    %   artifacts/addon_lifecycle/RUN/private/preferences directory. This
    %   refuses ordinary MATLAB preferences. Add-on installation and
    %   registration roots use that session's contained default add-on root.
    %   Its default is checked before any installation, so overwrite resets
    %   remain in scratch. Every destructive add-on operation checks
    %   actual registered paths against the canonical scratch directory.
    %
    %   Isolation uses a version-specific internal MATLAB root initializer
    %   in this developer-only helper. Product code has no such dependency.
    %   Scratch preferences, metadata and a JSON report remain for review.
    %   User add-on installations are never overwritten or uninstalled.
    %
    %   REPORT = verifyAddonLifecycle(...,PreflightOnly=true) verifies
    %   scratch roots and package identity without installing an add-on.
    %   The same archive may be supplied twice for this preflight.
    %
    %   REPORT = verifyAddonLifecycle(...,VerifyLearn=true) also verifies
    %   the installed eighteen-sheet curriculum and runs its native DoE
    %   live sheet using the installed public paths.
    %
    %   REPORT = verifyAddonLifecycle(...,ExamplesOnPath=true) requires the
    %   public examples and Learn folders on the installed path. The default
    %   retains the earlier root-only installation check.
    %
    %   See also matlab.addons.install, matlab.addons.uninstall,
    %       smokePackagedToolbox
    arguments
        previousPackage {mustBeTextScalar}
        currentPackage {mustBeTextScalar}
        options.PreflightOnly (1,1) ...
            {mustBeA(options.PreflightOnly,'logical')} = false
        options.VerifyLearn (1,1) ...
            {mustBeA(options.VerifyLearn,'logical')} = false
        options.ExamplesOnPath (1,1) ...
            {mustBeA(options.ExamplesOnPath,'logical')} = false
    end
    workspace = canonical(fileparts(fileparts(mfilename('fullpath'))));
    lifecycleParent = canonical(fullfile(workspace,'artifacts','addon_lifecycle'));
    preferences = canonical(prefdir);
    [privateRoot,leaf] = fileparts(preferences);
    [runRoot,privateLeaf] = fileparts(privateRoot);
    runRoot = canonical(runRoot);
    if ~strcmp(leaf,'preferences') || ~strcmp(privateLeaf,'private') || ...
            ~inside(lifecycleParent,runRoot) || ...
            strcmpi(lifecycleParent,runRoot)
        error('patworks:addonLifecycle:UnsafePreferences', ...
            ['Start a fresh batch with MATLAB_PREFDIR set to a unique ' ...
             'artifacts/addon_lifecycle/RUN/private/preferences directory.']);
    end
    if ~strcmp(version('-release'),'2024b') || ~usejava('jvm') || ...
            isempty(which('matlab.internal.addons.util.setInstallationRootAndRegistrationRoot'))
        error('patworks:addonLifecycle:UnsupportedRelease', ...
            'Scratch root isolation is verified only for MATLAB R2024b with Java.');
    end
    requireContained(workspace,runRoot);
    requireContained(runRoot,preferences);
    previousPackage = canonical(previousPackage);
    currentPackage = canonical(currentPackage);
    requireContained(workspace,previousPackage);
    requireContained(workspace,currentPackage);
    previous = packageIdentity(previousPackage);
    current = packageIdentity(currentPackage);
    expectedIdentifier = "c34a7296-2a27-41f3-8e54-fa8f047b7224";
    if previous.Identifier~=expectedIdentifier || current.Identifier~=expectedIdentifier
        error('patworks:addonLifecycle:WrongIdentifier', ...
            'Both archives must carry the expected PATworks identifier.');
    end
    if ~options.PreflightOnly && ~newerVersion(current.Version,previous.Version)
        error('patworks:addonLifecycle:VersionOrder', ...
            'The replacement archive must have a greater dotted numeric version.');
    end
    marker = fullfile(runRoot,'.patworks-addon-lifecycle');
    if isfile(marker)
        error('patworks:addonLifecycle:ReusedSession', ...
            'Use a fresh run/preferences directory for each lifecycle verification.');
    end
    writeText(marker,"Scratch-only PATworks lifecycle validation.");
    originalFolder = pwd;
    originalPath = path;
    originalRNG = rng;
    originalVisibility = get(groot,'DefaultFigureVisible');
    originalFigures = findall(groot,'Type','figure');
    sessionCleanup = onCleanup(@() restoreSession(originalFolder, ...
        originalPath,originalRNG,originalVisibility,originalFigures));
    cd(runRoot);
    restoredefaultpath;
    addpath(fullfile(workspace,'tools'));
    set(groot,'DefaultFigureVisible','off');
    defaultRoot = string(matlab.internal.addons.util.retrieveAddOnsInstallationFolder());
    if strlength(defaultRoot)==0
        error('patworks:addonLifecycle:RootMismatch', ...
            'The fresh session has no default add-on installation root.');
    end
    installRoot = canonical(defaultRoot);
    requireContained(runRoot,installRoot);
    registrationRoot = installRoot;
    mkdir(installRoot);
    [~,runLeaf] = fileparts(runRoot);
    externalRoot = lifecycleParent;
    externalBefore = directorySnapshot(externalRoot,runLeaf);
    report = struct('Passed',false,'Release',string(version('-release')), ...
        'RunRoot',string(runRoot),'PreferencesRoot',string(preferences), ...
        'InstallationRoot',string(installRoot), ...
        'RegistrationRoot',string(registrationRoot), ...
        'InitialDefaultInstallationRoot',string(installRoot), ...
        'Identifier',expectedIdentifier,'PreviousPackage',previous, ...
        'CurrentPackage',current,'Isolation', ...
        "Nested fresh MATLAB_PREFDIR with contained default add-on root; identical install/registration roots; registered paths checked before overwrite/uninstall.", ...
        'ExternalRoot',string(externalRoot), ...
        'ExternalSnapshotScope', ...
        "Top-level sibling names, sizes, types and modification times under addon_lifecycle, excluding this run; no user preferences, credentials or licensed source contents read.", ...
        'ExternalBefore',externalBefore);
    output = fullfile(runRoot,'lifecycle_report.json');
    matlab.internal.addons.util.setInstallationRootAndRegistrationRoot( ...
        installRoot,registrationRoot);
    actualRoot = canonical(matlab.internal.addons.util.retrieveAddOnsInstallationFolder());
    if ~strcmpi(actualRoot,installRoot)
        error('patworks:addonLifecycle:RootMismatch', ...
            'MATLAB did not activate the requested scratch installation root.');
    end
    report.VerifiedInstallationRoot = string(actualRoot);
    report.VerifiedRegistrationRoot = string(registrationRoot);
    existing = matlab.addons.installedAddons;
    if any(strcmpi(string(existing.Identifier),expectedIdentifier))
        error('patworks:addonLifecycle:PreexistingAddon', ...
            'The target identifier is already registered; no overwrite is permitted.');
    end
    if options.PreflightOnly
        report.PreflightPassed = true;
        report.Installed = false;
        report.ExternalAfter = directorySnapshot(externalRoot,runLeaf);
        report.ExternalSnapshotUnchanged = isequaln(externalBefore,report.ExternalAfter);
        if ~report.ExternalSnapshotUnchanged
            error('patworks:addonLifecycle:ExternalDirectoryChanged', ...
                'The observed external add-on directory metadata changed.');
        end
        report.ReportFile = string(output);
        writeText(output,jsonencode(report,PrettyPrint=true));
        fprintf('Scratch add-on roots verified without installation: %s\n',runRoot);
        return
    end
    cleanup = onCleanup(@() cleanupScratchAddon(expectedIdentifier,runRoot));
    try
        report.Before = targetCatalog(expectedIdentifier);
        oldInfo = matlab.addons.install(previousPackage,'overwrite',true);
        oldMetadata = containedMetadata(expectedIdentifier,previous.Version,runRoot);
        report.OldInstallation = table2struct(oldInfo);
        report.OldMetadata = oldMetadata;
        report.AfterOldInstall = requireSingleVersion(expectedIdentifier,previous.Version);
        % Inspect the old payload without loading its class definition.
        oldSource = string(fullfile(oldMetadata.installationRoot, ...
            '+patworks','Pipeline.m'));
        if ~isfile(oldSource)
            % Earlier sealed installers used the former package root.
            oldSource = string(fullfile(oldMetadata.installationRoot, ...
                '+chemotools','Pipeline.m'));
        end
        if ~isfile(oldSource)
            error('patworks:addonLifecycle:MissingOldPayload', ...
                'The old installed archive is missing its native Pipeline file.');
        end
        requireContained(canonical(oldMetadata.installationRoot),canonical(oldSource));
        report.OldPipelineSource = oldSource;
        %% Overwrite can uninstall only the verified scratch target version
        containedMetadata(expectedIdentifier,previous.Version,runRoot);
        newInfo = matlab.addons.install(currentPackage,'overwrite',true);
        newMetadata = containedMetadata(expectedIdentifier,current.Version,runRoot);
        report.NewInstallation = table2struct(newInfo);
        report.NewMetadata = newMetadata;
        report.AfterUpgrade = requireSingleVersion(expectedIdentifier,current.Version);
        rehash;
        newSource = string(which('patworks.Pipeline'));
        starterSource = string(which('patworks.GettingStarted'));
        requireContained(canonical(newMetadata.installationRoot),canonical(newSource));
        requireContained(canonical(newMetadata.installationRoot),canonical(starterSource));
        report.NewPipelineSource = newSource;
        report.GettingStartedSource = starterSource;
        if ~isempty(which('pls'))
            error('patworks:addonLifecycle:ExternalAddonPath', ...
                'The installed smoke check must exclude external chemometric add-ons.');
        end
        installedExamples = string(fullfile(newMetadata.installationRoot,'examples'));
        entries=string(strsplit(path,pathsep));
        examplesPresent=any(strcmpi(entries,installedExamples));
        learnPresent=any(strcmpi(entries,fullfile(installedExamples,'learn')));
        sourceRoot=string(fullfile(installedExamples,'learn','source'));
        sourcePresent=any(strcmpi(entries,sourceRoot) | ...
            startsWith(entries,sourceRoot+filesep,IgnoreCase=ispc));
        if options.ExamplesOnPath && (~examplesPresent || ~learnPresent || sourcePresent)
            error('patworks:addonLifecycle:PublicPathMapping', ...
                'Public examples/Learn must be mapped, with source companions excluded.');
        elseif ~options.ExamplesOnPath && examplesPresent
            error('patworks:addonLifecycle:ExamplesOnDefaultPath', ...
                'The installed toolbox must not add examples to the default path.');
        end
        report.PublicExamplesOnDefaultPath=examplesPresent;
        report.LearnOnDefaultPath=learnPresent;
        report.SourceCompanionsOnDefaultPath=sourcePresent;
        beforeIntroPath = path;
        starter = patworks.GettingStarted;
        assert(strcmp(path,beforeIntroPath), ...
            'patworks:addonLifecycle:IntroPath','GettingStarted changed the installed path.');
        if string(starter.Status)~="passed" || ~isfinite(starter.Metrics.TestRMSE)
            error('patworks:addonLifecycle:GettingStartedFailed', ...
                'Installed GettingStarted did not complete successfully.');
        end
        report.GettingStartedMetrics = starter.Metrics;
        close(starter.Figures(isgraphics(starter.Figures)));
        clear starter
        if options.VerifyLearn
            report.InstalledLearn=verifyInstalledLearn(newMetadata.installationRoot);
        end
        %% Public uninstall deletes only paths already verified in scratch
        containedMetadata(expectedIdentifier,current.Version,runRoot);
        matlab.addons.uninstall(expectedIdentifier,current.Version);
        report.AfterUninstall = targetCatalog(expectedIdentifier);
        if ~isempty(report.AfterUninstall)
            error('patworks:addonLifecycle:StillRegistered', ...
                'The scratch add-on remains registered after uninstall.');
        end
        if isfolder(string(newMetadata.installationRoot))
            error('patworks:addonLifecycle:PayloadRemains', ...
                'The scratch installed payload remains after uninstall.');
        end
        externalAfter = directorySnapshot(externalRoot,runLeaf);
        report.ExternalAfter = externalAfter;
        report.ExternalSnapshotUnchanged = isequaln(externalBefore,externalAfter);
        if ~report.ExternalSnapshotUnchanged
            error('patworks:addonLifecycle:ExternalDirectoryChanged', ...
                'The observed external add-on directory metadata changed.');
        end
        report.Passed = true;
        report.Published = false;
        report.UserAddonsModified = false;
        report.ReportFile = string(output);
        writeText(output,jsonencode(report,PrettyPrint=true));
        fprintf('Scratch install/upgrade/uninstall passed: %s -> %s\n', ...
            previous.Version,current.Version);
    catch problem
        report.ErrorIdentifier = string(problem.identifier);
        report.ErrorMessage = string(problem.message);
        report.Cleanup = cleanupScratchAddon(expectedIdentifier,runRoot);
        report.ExternalAfter = directorySnapshot(externalRoot,runLeaf);
        report.ExternalSnapshotUnchanged = isequaln(externalBefore,report.ExternalAfter);
        writeText(output,jsonencode(report,PrettyPrint=true));
        rethrow(problem)
    end
end

function identity = packageIdentity(file)
    if ~isfile(file) || ~endsWith(lower(string(file)),'.mltbx')
        error('patworks:addonLifecycle:PackageFile','Supply an existing .mltbx archive.');
    end
    archive = java.util.zip.ZipFile(file);
    cleanup = onCleanup(@() archive.close());
    addon = readXML(archive,'metadata/addonProperties.xml');
    core = readXML(archive,'metadata/coreProperties.xml');
    identity = struct('File',string(file),'Identifier',xmlValue(addon,'identifier'), ...
        'Version',xmlValue(core,'version'),'Name',xmlValue(core,'title'), ...
        'SHA256',fileHash(file));
end

function value = fileHash(file)
    descriptor = fopen(file,'rb');
    if descriptor<0
        error('patworks:addonLifecycle:PackageFile','Cannot read %s.',file);
    end
    cleanup = onCleanup(@() fclose(descriptor));
    digest = java.security.MessageDigest.getInstance('SHA-256');
    while true
        bytes = fread(descriptor,1048576,'*uint8');
        if isempty(bytes), break; end
        digest.update(typecast(bytes,'int8'));
    end
    value = string(lower(reshape(dec2hex(typecast(digest.digest(),'uint8'),2).',1,[])));
end

function document = readXML(archive,name)
    entry = archive.getEntry(name);
    if isempty(entry)
        error('patworks:addonLifecycle:PackageMetadata','Missing package metadata: %s',name);
    end
    stream = archive.getInputStream(entry);
    cleanup = onCleanup(@() stream.close());
    factory = javax.xml.parsers.DocumentBuilderFactory.newInstance();
    factory.setNamespaceAware(true);
    factory.setFeature('http://apache.org/xml/features/disallow-doctype-decl',true);
    factory.setXIncludeAware(false);
    factory.setExpandEntityReferences(false);
    document = factory.newDocumentBuilder().parse(stream);
end

function value = xmlValue(document,tag)
    nodes = document.getElementsByTagNameNS('*',tag);
    if nodes.getLength()~=1
        error('patworks:addonLifecycle:PackageMetadata','Expected one metadata %s.',tag);
    end
    value = string(nodes.item(0).getTextContent());
end

function result = newerVersion(current,previous)
    new = str2double(split(current,'.'));
    old = str2double(split(previous,'.'));
    if any(~isfinite([new;old])) || any([new;old]<0 | fix([new;old])~=[new;old])
        error('patworks:addonLifecycle:VersionFormat','Use dotted numeric release versions.');
    end
    width = max(numel(new),numel(old));
    new(end+1:width) = 0;
    old(end+1:width) = 0;
    first = find(new~=old,1);
    result = ~isempty(first) && new(first)>old(first);
end

function rows = requireSingleVersion(identifier,version)
    rows = targetCatalog(identifier);
    if numel(rows)~=1 || string(rows.Version)~=version || ~rows.Enabled
        error('patworks:addonLifecycle:VersionRegistration', ...
            'Expected exactly the requested enabled scratch add-on version.');
    end
end

function rows = targetCatalog(identifier)
    installed = matlab.addons.installedAddons;
    selected = strcmpi(string(installed.Identifier),identifier);
    rows = table2struct(installed(selected,:));
end

function metadata = containedMetadata(identifier,version,root)
    metadata = matlab.internal.addons.registry.getMetadata(identifier,version);
    requireContained(root,canonical(metadata.installationRoot));
    requireContained(root,canonical(metadata.registrationRoot));
end

function result = cleanupScratchAddon(identifier,root)
    result = struct('Passed',true,'UninstalledVersions',strings(0,1),'Message',"");
    try
        rows = targetCatalog(identifier);
        for index = 1:numel(rows)
            version = string(rows(index).Version);
            containedMetadata(identifier,version,root);
            matlab.addons.uninstall(identifier,version);
            result.UninstalledVersions(end+1,1) = version;
        end
    catch problem
        result.Passed = false;
        result.Message = string(problem.message);
        warning('patworks:addonLifecycle:ScratchCleanup', ...
            'Scratch cleanup stopped: %s',problem.message);
    end
end

function snapshot = directorySnapshot(folder,exclude)
    snapshot = struct('Name',{},'Bytes',{},'IsDirectory',{},'Modified',{});
    if strlength(string(folder))==0 || ~isfolder(folder), return; end
    entries = dir(folder);
    entries = entries(~ismember({entries.name},{'.','..',exclude}));
    [~,order] = sort(string({entries.name}));
    entries = entries(order);
    for index = 1:numel(entries)
        snapshot(index) = struct('Name',string(entries(index).name), ...
            'Bytes',entries(index).bytes,'IsDirectory',entries(index).isdir, ...
            'Modified',entries(index).datenum);
    end
end

function value = canonical(value)
    value = char(java.io.File(char(value)).getCanonicalPath());
end

function result = inside(root,value)
    root = string(root);
    value = string(value);
    if ispc, root=lower(root); value=lower(value); end
    result = value==root || startsWith(value,root+filesep);
end

function requireContained(root,value)
    if ~inside(root,value)
        error('patworks:addonLifecycle:OutsideScratch', ...
            'Refusing an operation outside the verified root: %s',value);
    end
end

function writeText(file,value)
    descriptor = fopen(file,'w','n','UTF-8');
    if descriptor<0
        error('patworks:addonLifecycle:ReportFile','Cannot write %s.',file);
    end
    cleanup = onCleanup(@() fclose(descriptor));
    fprintf(descriptor,'%s',value);
end

function restoreSession(folder,savedPath,savedRNG,visibility,figures)
    created = setdiff(findall(groot,'Type','figure'),figures);
    close(created(isgraphics(created)));
    path(savedPath);
    cd(folder);
    rng(savedRNG);
    set(groot,'DefaultFigureVisible',visibility);
end
