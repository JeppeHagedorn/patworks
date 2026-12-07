function spec = toolboxSpecification()
    %toolboxSpecification - Describe the native toolbox interface and scope
    %   SPEC = toolboxSpecification returns the preview identity, file
    %   classification and current function/class inventory. Inventory
    %   entries are cells because class and function records differ.
    %
    %   This is a source inventory, not numerical validation or a claim
    %   that every public member and option has been exhaustively tested.
    %   Class member contracts remain in the class files and help text.
    %
    %   See also tbxManifest, matlab.addons.toolbox.ToolboxOptions
    root = fileparts(fileparts(mfilename('fullpath')));
    spec.toolbox = struct('name',"PATworks", ...
        'version',"0.20.0", ...
        'identifier',"c34a7296-2a27-41f3-8e54-fa8f047b7224", ...
        'summary',"Native MATLAB R2026b chemometrics, spectral preprocessing, Monte Carlo diagnostics, and PAT validation", ...
        'purpose',"Native chemometric workflows, interactive R2026b diagnostics, Monte Carlo uncertainty, and credited public studies; no external vendor runtime dependency", ...
        'sourcePath',string(root),'minimumMatlabRelease',"R2026b", ...
        'releaseStatus',"Release 0.20.0; validated on MATLAB R2026b", ...
        'supportedPlatforms',struct('Win64',true,'Glnxa64',true, ...
            'Maci64',true,'MatlabOnline',true));
    files = dir(fullfile(root,'+patworks','**','*.m'));
    paths = sort(string(fullfile({files.folder},{files.name})));
    spec.entries = cell(numel(paths),1);
    for index = 1:numel(paths)
        relative = extractAfter(paths(index),strlength(string(root))+1);
        normalized = replace(relative,filesep,'/');
        withoutExtension = extractBefore(normalized,strlength(normalized)-1);
        name = erase(replace(withoutExtension,'/','.'),'+');
        lines = splitlines(string(fileread(paths(index))));
        trimmed = strtrim(lines);
        first = find(strlength(trimmed)>0 & ~startsWith(trimmed,'%'),1);
        if isempty(first)
            commentIdx = find(startsWith(trimmed,'%'),1);
            h1 = "";
            if ~isempty(commentIdx)
                h1 = strtrim(extractAfter(trimmed(commentIdx),1));
            end
            spec.entries{index} = struct('function',name,'file',relative, ...
                'signature',"% Contents",'h1',h1,'category',"Core", ...
                'visibility',"public",'type',"contents");
            continue
        end
        declaration = trimmed(first);
        last = first;
        while endsWith(declaration,'...') && last<numel(trimmed)
            last = last+1;
            declaration = extractBefore(declaration,strlength(declaration)-2)+ ...
                " "+trimmed(last);
        end
        h1 = "";
        if last<numel(trimmed) && startsWith(trimmed(last+1),'%')
            h1 = strtrim(extractAfter(trimmed(last+1),1));
        end
        visibility = "public";
        if contains(normalized,'/+internal/') || contains(normalized,'/private/')
            visibility = "internal";
        end
        type = "function";
        if startsWith(declaration,'classdef')
            type = "classdef";
        end
        parts = split(normalized,'/');
        category = "Core";
        if numel(parts)>2
            category = erase(parts(2),'+');
        end
        entry = struct('function',name,'file',relative, ...
            'signature',declaration,'h1',h1,'category',category, ...
            'visibility',visibility,'type',type);
        if type=="classdef"
            entry.methods = {};
            entry.properties = {};
            entry.memberInventory = "Consult source help; not reflected during inventory";
        end
        spec.entries{index} = entry;
    end
    spec.includedAssets = { ...
        struct('path',"+patworks",'reason',"Native code, internal JSON, six MIT-source CSV files and nine credited numeric public studies"), ...
        struct('path',"examples",'reason',"Native method demos, live Learn walkthroughs and readable sources using bundled data"), ...
        struct('path',"docs",'reason',"User documentation, compatibility and provenance records"), ...
        struct('path',"doc/html, info.xml",'reason',"The docs/ guides as MATLAB documentation browser pages"), ...
        struct('path',"third_party",'reason',"Required upstream and adapted-code licenses/notices"), ...
        struct('path',"README.md, LICENSE, +patworks/setup.m, +patworks/GettingStarted.m", ...
            'reason',"Install/start documentation, license and qualified entry points")};
    spec.excluded = { ...
        struct('path',"tests",'reason',"Developer validation and fixtures; executed before packaging"), ...
        struct('path',"tools, buildUtilities, buildfile.m",'reason',"Developer/reference/build infrastructure"), ...
        struct('path',"artifacts, upstream, .venv, .git, .github, release", ...
            'reason',"Generated results, source checkout, environments and repository/release state"), ...
        struct('path',"External vendor toolbox files", ...
            'reason',"Retired vendor adapters and external source trees are excluded; credited native ports have no external runtime dependency"), ...
        struct('path',"Root setup.m, GettingStarted.m and development runners", ...
            'reason',"Legacy checkout aliases and developer tools are not added to a colleague's MATLAB path")};
    spec.inventoryNote = "File inventory does not establish execution, test coverage or option parity.";
end
