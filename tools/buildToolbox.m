function report = buildToolbox(settings)
    %buildToolbox - Package the allowlisted source as a local preview toolbox
    %   REPORT = buildToolbox copies allowed files to a clean staging
    %   folder under artifacts/patworks_package_stage, builds the .mltbx
    %   under release, and saves artifacts/package_report.json. Existing
    %   files in this dedicated stage are replaced only after path/marker
    %   verification. Files elsewhere in the workspace are not removed.
    %
    %   This function performs packaging only. Use BUILDTOOL PACKAGE from
    %   the repository root for the check/test/coverage/package task chain.
    %   No toolbox is installed and no release is published by this helper.
    %
    %   REPORT = buildToolbox(PayloadRoot=FOLDER) takes the allowlisted
    %   payload from a verified staging folder inside workspace artifacts.
    %   Existing versioned installers are never overwritten.
    %
    %   See also buildtool, matlab.addons.toolbox.packageToolbox
    arguments
        settings.PayloadRoot {mustBeTextScalar}=""
    end
    root = fileparts(fileparts(mfilename('fullpath')));
    oldPath = path;
    cleanup = onCleanup(@() path(oldPath));
    addpath(fullfile(root,'buildUtilities'));
    spec = toolboxSpecification();
    manifest = tbxManifest();
    if isempty(manifest.included)
        error('patworks:build:EmptyManifest','The packaging manifest is empty.');
    end
    payloadRoot=string(root);
    if strlength(string(settings.PayloadRoot))>0
        payloadRoot=canonicalPath(settings.PayloadRoot);
        verifyContainedPath(fullfile(root,'artifacts'),payloadRoot);
        if ~isfolder(payloadRoot)
            error('patworks:build:MissingPayload','Verified payload folder is missing.');
        end
    end
    destination=fullfile(root,'release',spec.toolbox.version);
    outputFile=fullfile(destination,"PATworks_MATLAB_"+spec.toolbox.version+".mltbx");
    if isfile(outputFile)
        error('patworks:build:ImmutableRelease', ...
            'The versioned installer already exists. Use a new version.');
    end
    if ~all(isfile(fullfile(payloadRoot,manifest.included)))
        error('patworks:build:IncompletePayload','The staged payload is incomplete.');
    end
    stage = fullfile(root,'artifacts','patworks_package_stage');
    verifyStageLocation(root,stage);
    marker = fullfile(stage,'.patworks-package-stage');
    if isfolder(stage)
        if ~isfile(marker)
            error('patworks:build:UnrecognizedStage', ...
                'Existing PATworks stage has no build marker; inspect it before replacing it.');
        end
        rmdir(stage,'s');
    end
    mkdir(stage);
    writeText(marker,"Generated PATworks package staging folder.");
    files = manifest.included;
    stagedFiles = strings(numel(files),1);
    for index = 1:numel(files)
        source = fullfile(payloadRoot,files(index));
        target = fullfile(stage,files(index));
        verifyContainedPath(payloadRoot,source);
        verifyContainedPath(stage,target);
        parent = fileparts(target);
        if ~isfolder(parent)
            mkdir(parent);
        end
        copyfile(source,target);
        stagedFiles(index) = target;
    end
    [searchFiles, docSearch] = buildDocumentationSearch(stage);
    stagedFiles = [stagedFiles; searchFiles];
    publicPaths=[string(stage);string(fullfile(stage,'examples')); ...
        string(fullfile(stage,'examples','learn'))];
    options = matlab.addons.toolbox.ToolboxOptions(stage,spec.toolbox.identifier, ...
        ToolboxFiles=stagedFiles,ToolboxMatlabPath=publicPaths);
    options.ToolboxName = spec.toolbox.name;
    options.ToolboxVersion = spec.toolbox.version;
    options.ToolboxImageFile = fullfile(stage,'docs','branding','patworks-logo-v1.png');
    options.Summary = spec.toolbox.summary;
    if isprop(options,'PackageName'),options.PackageName="patworks";end
    options.MinimumMatlabRelease = spec.toolbox.minimumMatlabRelease;
    platforms=spec.toolbox.supportedPlatforms;
    if isfield(options.SupportedPlatforms,'Mac') && isfield(platforms,'Maci64')
        platforms.Mac=platforms.Maci64;platforms=rmfield(platforms,'Maci64');
    end
    options.SupportedPlatforms=platforms;
    guide = fullfile(stage,'examples','learn','exploreDatasets.m');
    if isfile(guide)
        options.ToolboxGettingStartedGuide = guide;
    end
    if ~isfolder(destination)
        mkdir(destination);
    end
    options.OutputFile=outputFile;
    effective = sort(options.ToolboxFiles(:));
    if ~isequal(effective,sort(stagedFiles(:)))
        error('patworks:build:FileSetMismatch', ...
            'ToolboxOptions changed the allowlisted file set. Inspect before packaging.');
    end
    matlab.addons.toolbox.packageToolbox(options);
    output = dir(options.OutputFile);
    if isempty(output) || output.bytes==0
        error('patworks:build:MissingArtifact','The toolbox package was not created.');
    end
    report = struct('Name',spec.toolbox.name,'Version',spec.toolbox.version, ...
        'Identifier',spec.toolbox.identifier,'OutputFile',options.OutputFile, ...
        'Bytes',output.bytes,'StageRoot',string(stage),'PayloadRoot',payloadRoot, ...
        'FileCount',numel(files),'DocumentationSearch',docSearch, ...
        'MatlabPath',publicPaths, ...
        'Files',files,'MatlabRelease',string(version('-release')), ...
        'Validation',"Packaging only; quality gates belong to buildtool package", ...
        'Distribution',"Local preview; not installed or published", ...
        'Dependencies',{manifest.products},'OptionalIntegrations',{manifest.addons});
    report.PackageName="patworks";
    report.MinimumMatlabRelease=string(options.MinimumMatlabRelease);
    report.MaximumMatlabRelease=string(options.MaximumMatlabRelease);
    report.SupportedPlatforms=options.SupportedPlatforms;
    report.Summary=string(options.Summary);
    writeText(fullfile(root,'artifacts','package_report.json'), ...
        jsonencode(report,PrettyPrint=true));
    fprintf('Package: %s (%d bytes; %d allowlisted files)\n', ...
        options.OutputFile,output.bytes,numel(files));
end

function verifyStageLocation(root, stage)
    expected = fullfile(root,'artifacts','patworks_package_stage');
    actualPath = canonicalPath(stage);
    expectedPath = canonicalPath(expected);
    if ~strcmpi(actualPath,expectedPath)
        error('patworks:build:UnsafeStage','Staging must remain inside artifacts/patworks_package_stage.');
    end
    verifyContainedPath(root,actualPath);
end

function verifyContainedPath(parent, child)
    parentPath = canonicalPath(parent);
    childPath = canonicalPath(child);
    if ~startsWith(lower(childPath),lower(parentPath+filesep))
        error('patworks:build:UnsafePath','A packaging path escapes the intended source or stage folder.');
    end
end

function value = canonicalPath(value)
    value = patworks.internal.canonicalPath(value);
end

function writeText(file, contents)
    [fileID,message] = fopen(file,'w','n','UTF-8');
    if fileID<0
        error('patworks:build:WriteFailure','Could not write build metadata: %s',message);
    end
    cleanup = onCleanup(@() fclose(fileID));
    fprintf(fileID,'%s\n',contents);
end

function [files, status] = buildDocumentationSearch(stage)
    % Index the staged doc/html pages for the documentation browser's search
    % box (builddocsearchdb). The index is generated, so it lives only in the
    % package, never in the repository. Without it the pages still open from
    % the Contents pane, so a failure is a warning, not a packaging error.
    files = strings(0,1);
    html = fullfile(stage,'doc','html');
    if ~isfolder(html)
        status = "no doc/html";
        return
    end
    % builddocsearchdb indexes documentation that MATLAB has registered, i.e.
    % whose info.xml is on the path: put the staged root there while it runs.
    oldPath = path;
    restorePath = onCleanup(@() path(oldPath));
    addpath(stage);
    try
        evalc('builddocsearchdb(html)');
        listing = dir(fullfile(html,'helpsearch*','**','*'));
        listing = listing(~[listing.isdir]);
        files = string(fullfile({listing.folder},{listing.name})).';
        if isempty(files)
            error('patworks:build:EmptyDocSearch','builddocsearchdb wrote no index files.');
        end
        status = "built (" + numel(files) + " files)";
    catch err
        warning('patworks:build:NoDocSearch', ...
            'The documentation search index was not built (%s: %s); the pages are packaged without it.', ...
            err.identifier, err.message);
        status = "not built: " + string(err.identifier) + ": " + string(err.message);
    end
end
