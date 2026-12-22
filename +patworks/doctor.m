function report = doctor(options)
    %doctor - Check where MATLAB finds PATworks and its examples
    %   REPORT = patworks.doctor() checks the current folder and the MATLAB
    %   search path for package roots. Providers records where a few core
    %   functions, the Workbench, Compare and Predict windows and two
    %   optional Learn examples resolve. When two copies are
    %   present, even a single missing helper can come from the other copy.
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
    names = ["patworks.version";"patworks.Pipeline";"patworks.regression.PLS"; ...
        "patworks.decomposition.PCA";"patworks.io.FeatureSchema"; ...
        "patworks.internal.parallelPlan";"patworks.metrics.rpd"; ...
        "patworks.io.exportModel";"patworks.app.Workbench";"patworks.app.Compare"; ...
        "patworks.app.Predict";"beerPLSCalibration";"beerMissingBands"];
    files = ["+patworks/version.m";"+patworks/Pipeline.m"; ...
        "+patworks/+regression/PLS.m";"+patworks/+decomposition/PCA.m"; ...
        "+patworks/+io/FeatureSchema.m";"+patworks/+internal/parallelPlan.m"; ...
        "+patworks/+metrics/rpd.m";"+patworks/+io/exportModel.m"; ...
        "+patworks/+app/Workbench.m";"+patworks/+app/Compare.m";"+patworks/+app/Predict.m"; ...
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
    if isempty(primary) || any(~expected & provider~="missing")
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
        'Roots',rootInfo,'Providers',providers,'LearnAvailable',expected(end));
    if nargout==0
        fprintf('PATworks %s (%d roots)\n%s\n',status,numel(roots),action);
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

function value = keys(value)
    if ispc
        value = lower(replace(value,"/","\"));
    end
end
