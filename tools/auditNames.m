function report = auditNames(packageRoot,options)
    %auditNames - Inspect names exposed beside MATLAB and optional add-ons
    %   REPORT = auditNames compares public top-level names with the
    %   current MATLAB/third-party path before adding the source checkout.
    %   Qualified package files must resolve inside this checkout. The
    %   caller's path and current folder are restored after inspection.
    %   REPORT = auditNames(FOLDER) inspects an extracted/staged package.
    %   REPORT = auditNames(...,PublicExamples=true) audits the installed
    %   root, public examples and Learn paths together.
    %
    %   See also which, toolboxSpecification, tbxManifest
    arguments
        packageRoot {mustBeTextScalar} = ""
        options.PublicExamples (1,1) {mustBeA(options.PublicExamples,'logical')}=false
        options.ReportFile {mustBeTextScalar}=""
    end
    workspace = fileparts(fileparts(mfilename('fullpath')));
    root = workspace;
    if strlength(string(packageRoot))>0
        root=char(patworks.internal.canonicalPath(packageRoot));
    end
    assert(isfile(fullfile(root,'+patworks','Pipeline.m')), ...
        'patworks:naming:PackageRoot','Folder must contain +patworks.');
    originalPath = path;
    originalFolder = pwd;
    cleanup = onCleanup(@() restore(originalPath,originalFolder)); %#ok<NASGU>
    destination = fullfile(workspace,'artifacts','naming');
    if ~isfolder(destination), mkdir(destination); end
    cd(destination);
    paths = string(strsplit(path,pathsep));
    normalizedRoot = replace(lower(string(workspace)),'\','/');
    normalized = replace(lower(paths),'\','/');
    local = normalized==normalizedRoot | startsWith(normalized,normalizedRoot+"/");
    path(strjoin(paths(~local),pathsep));
    rootFiles = dir(fullfile(root,'*.m'));
    exampleFiles = dir(fullfile(root,'examples','*.m'));
    globalFiles = [rootFiles(:);exampleFiles(:)];
    if options.PublicExamples
        learnFiles=dir(fullfile(root,'examples','learn','*.m'));   % plain-text Live Scripts
        globalFiles=[globalFiles;learnFiles(:)];
    end
    names = strings(numel(globalFiles),1);
    before = cell(numel(globalFiles),1);
    for index=1:numel(globalFiles)
        [~,names(index)] = fileparts(globalFiles(index).name);
        before{index} = string(which(char(names(index)),'-all'));
    end
    knownNames = ["dataset","isdataset","pls","pca","setup","GettingStarted", ...
        "runTests","runtests","runPATworksTests"];
    known = cell(numel(knownNames),1);
    for index=1:numel(knownNames)
        known{index} = struct('Name',knownNames(index), ...
            'BaselineMatches',string(which(char(knownNames(index)),'-all')));
    end
    addpath(root);
    publicPaths=string(root);
    if options.PublicExamples
        publicPaths=[publicPaths;string(fullfile(root,'examples')); ...
            string(fullfile(root,'examples','learn'))];
        addpath(publicPaths(2),publicPaths(3));
    end
    defaultAfter = cell(numel(globalFiles),1);
    for index=1:numel(globalFiles)
        defaultAfter{index} = string(which(char(names(index)),'-all'));
    end
    addpath(fullfile(root,'examples'));
    globals = cell(numel(globalFiles),1);
    conflicts = strings(0,1);
    for index=1:numel(globalFiles)
        after = string(which(char(names(index)),'-all'));
        expected = string(fullfile(globalFiles(index).folder,globalFiles(index).name));
        baseline = before{index};
        baseline = baseline(strlength(baseline)>0);
        conflict = ~isempty(baseline) && any(~strcmpi(baseline,expected));
        if conflict, conflicts(end+1,1)=names(index); end
        globals{index} = struct('Name',names(index),'BaselineMatches',baseline, ...
            'WithDefaultPath',defaultAfter{index},'WithExamplesOptIn',after, ...
            'DefaultEntry',options.PublicExamples || index<=numel(rootFiles), ...
            'BaselineNameExists',conflict);
    end
    files = dir(fullfile(root,'+patworks','**','*.m'));
    qualified = cell(numel(files),1);
    wrong = strings(0,1);
    for index=1:numel(files)
        expected = string(fullfile(files(index).folder,files(index).name));
        relative = extractAfter(expected,strlength(string(root))+1);
        name = erase(replace(extractBefore(replace(relative,'\','/'), ...
            strlength(relative)-1),'/','.'),'+');
        actual = string(which(char(name)));
        correct = strcmpi(actual,expected);
        if ~correct, wrong(end+1,1)=name; end
        qualified{index} = struct('Name',name,'ResolvesToExpectedFile',correct);
    end
    report = struct('MATLABVersion',version, ...
        'DateUTC',string(datetime('now',TimeZone='UTC')), ...
        'Scope',"Current MATLAB and add-on path; requested public path configuration", ...
        'DefaultPathEntries',publicPaths,'ExamplesAddedByDefault',options.PublicExamples, ...
        'LearnAddedByDefault',options.PublicExamples, ...
        'TopLevel', {globals},'KnownProductNames',{known}, ...
        'VisibleBaselineConflicts',conflicts, ...
        'QualifiedFiles', {qualified},'WrongQualifiedResolution',wrong, ...
        'PackageFoldersAddedDirectly',false, ...
        'Pass',isempty(wrong) && isempty(conflicts));
    reportFile=string(options.ReportFile);
    if strlength(reportFile)==0, reportFile=fullfile(destination,'report.json'); end
    if ~isfolder(fileparts(reportFile)), mkdir(fileparts(reportFile)); end
    writelines(string(jsonencode(report,PrettyPrint=true)),reportFile);
    fprintf('Qualified files: %d; wrong resolution: %d; baseline name matches: %d\n', ...
        numel(files),numel(wrong),numel(conflicts));
    disp(conflicts);
    for index=1:numel(known)
        disp(known{index});
    end
end

function restore(originalPath,originalFolder)
    cd(originalFolder);
    path(originalPath);
end
