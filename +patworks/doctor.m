function report = doctor(options)
    %doctor - Check where MATLAB finds PATworks and its examples
    %   REPORT = patworks.doctor() checks the current folder and the MATLAB
    %   search path for package roots. Providers records where a few core
    %   functions and two optional Learn examples resolve. When two copies are
    %   present, even a single missing helper can come from the other copy.
    %   DamagedFiles lists those of these files that are empty in this copy,
    %   and Contents.m when it is missing or states no version. Status is then
    %   "incomplete": copy or install the toolbox again.
    %
    %   With no output, doctor prints the result and a suggested next step.
    %   It does not change folders, the path, installation or preferences.
    %
    %   Options:
    %       IncludePaths - false (default) reports numbered roots for sharing.
    %                      Set true to see local paths in the returned report.
    %
    %   Notes:
    %       Run in a fresh session after changing installations. This check
    %       samples providers and cannot certify a complete installation.
    %       An absent example on a source-only path is optional.
    %
    %   Example:
    %       health = patworks.doctor();
    %       disp(health.Status)
    %
    %   See also patworks.setup, patworks.version, which
    arguments
        options.IncludePaths (1,1) logical = false
    end
    here = string(pwd);
    folders = [here; reshape(split(string(path),pathsep),[],1)];
    folders = folders(strlength(folders)>0);
    folders = regexprep(folders,'(?<=[^:/\\])[/\\]+$','');
    folders = folders(isfolder(fullfile(folders,'+patworks')));
    [~,first] = unique(keys(folders),'stable');
    roots = folders(first);
    rootID = "root-"+string((1:numel(roots))');
    owningRoot = string(fileparts(fileparts(mfilename('fullpath'))));
    primary = find(keys(roots)==keys(owningRoot),1);
    current = keys(roots)==keys(here);
    source = isfile(fullfile(roots,'tools','validateRelease.m'));
    rootInfo = table(rootID,current,source, ...
        VariableNames=["ID","CurrentFolder","SourceCheckout"]);
    if options.IncludePaths
        rootInfo.Folder = roots;
    end
    contents = "+patworks/Contents.m";
    names = ["patworks.version";"patworks.Pipeline";"patworks.regression.PLS"; ...
        "patworks.decomposition.PCA";"patworks.io.FeatureSchema"; ...
        "patworks.internal.parallelPlan";"patworks.metrics.rpd"; ...
        "patworks.io.exportModel";"beerPLSCalibration";"beerMissingBands"];
    files = ["+patworks/version.m";"+patworks/Pipeline.m"; ...
        "+patworks/+regression/PLS.m";"+patworks/+decomposition/PCA.m"; ...
        "+patworks/+io/FeatureSchema.m";"+patworks/+internal/parallelPlan.m"; ...
        "+patworks/+metrics/rpd.m";"+patworks/+io/exportModel.m"; ...
        "examples/learn/beerPLSCalibration.m";"examples/learn/beerMissingBands.m"];
    optional = ismember(names,["beerPLSCalibration","beerMissingBands"]);
    resolved = strings(size(names));
    provider = repmat("missing",size(names));
    expected = false(size(names));
    for k=1:numel(names)
        resolved(k) = string(which(names(k)));
        if resolved(k)==""
            continue
        end
        target = fullfile(roots,replace(files(k),"/",filesep));
        index = find(keys(target)==keys(resolved(k)),1);
        provider(k) = "outside";
        if ~isempty(index)
            provider(k) = rootID(index);
            expected(k) = isequal(index,primary);
        end
    end
    providers = table(names,provider,optional,expected, ...
        VariableNames=["Name","Root","Optional","FromThisCopy"]);
    if options.IncludePaths
        providers.ResolvedFile = resolved;
    end
    damaged = damagedFiles(owningRoot,contents,files);
    if ~isempty(damaged)
        status = "incomplete";
        action = "Files of this copy are empty or damaged (DamagedFiles). Copy or install the toolbox again; others may be empty too.";
    elseif isempty(primary) || any(~expected & provider~="missing")
        status = "mixed-providers";
        action = "Inspect Providers, then start a fresh session with one PATworks root and its matching examples.";
    elseif any(~optional & provider=="missing")
        status = "incomplete";
        action = "Inspect missing providers and restore one complete copy of the toolbox.";
    elseif numel(roots)>1
        status = "multiple-roots";
        action = "Use patworks.doctor(IncludePaths=true) locally to identify the extra roots.";
    else
        status = "ok";
        action = "Core providers resolve to one root.";
    end
    report = struct('Status',status,'Action',action,'RootCount',numel(roots), ...
        'Roots',rootInfo,'Providers',providers,'DamagedFiles',damaged, ...
        'LearnAvailable',expected(end));
    if nargout==0
        fprintf('PATworks %s (%d roots)\n%s\n',status,numel(roots),action);
        for file = reshape(damaged,1,[]), fprintf('  %s\n',file); end
        if options.IncludePaths
            disp(rootInfo)
        end
        if status~="ok"
            disp(providers)
        end
        if ~report.LearnAvailable
            fprintf('Learn example unavailable here. A source checkout can add examples/learn separately.\n');
        end
        clear report   % printed already; do not also display it as ans
    end
end

function damaged = damagedFiles(root,contents,files)
    % Files of the copy in ROOT without content, as names relative to it.
    % CONTENTS must also exist and state a version, as patworks.version reads it.
    damaged = strings(0,1);
    if isempty(regexp(textOf(root,contents),'Version\s+\S+','once'))
        damaged = contents;
    end
    for file = reshape(files,1,[])
        if isfile(fullfile(root,file)) && ~any(textOf(root,file)>' ')
            damaged(end+1,1) = file; %#ok<AGROW>
        end
    end
end

function text = textOf(root,file)
    text = '';
    if isfile(fullfile(root,file)), text = fileread(fullfile(root,file)); end
end

function value = keys(value)
    if ispc
        value = lower(replace(value,"/","\"));
    end
end
