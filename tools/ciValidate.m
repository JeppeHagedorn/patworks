function report = ciValidate(options)
    %ciValidate - Analyze and run the complete suite in an isolated profile
    %   REPORT = ciValidate writes JUnit, Cobertura, SARIF and a compact
    %   environment/result summary under artifacts/ci. Every test class is
    %   loaded explicitly. Analysis errors, test failures and unexpected
    %   incomplete tests fail the gate after available reports are saved.
    %
    %   REPORT = ciValidate(Profile=NAME,Mode="base-path") restores default
    %   paths, removes Statistics/PCT product paths and verifies that fitrsvm
    %   and gcp cannot be resolved. This simulates missing callable products;
    %   it does not establish their physical absence from the installation.
    %
    %   REPORT = ciValidate(RequirePCT=true,RequireStatistics=true) requires
    %   those optional products to be callable. Expected dependency skips
    %   are counted and listed separately. Session path, figure visibility,
    %   thread limit and global random stream/state are restored on exit.
    %
    %   Tests that record a known bug with assumeFail("Known bug: ...") are
    %   listed under Tests.KnownBugDetails and do not fail the gate.
    %
    %   Per-namespace line coverage (+patworks/+<ns>; "(top-level)" for
    %   files directly in +patworks) is printed after every run and compared
    %   with tools/coverageFloors.json. CoverageFloors="auto" (default) fails
    %   the gate when a namespace drops below its floor only in Mode
    %   "base-path" (the CI base profile); "enforce" always fails, "report"
    %   never does.
    %
    %   REPORT = ciValidate(Tests="app") is the fast lane for GUI branches:
    %   the analysis still covers every source file, but only the app test
    %   classes run (tests/App*Test.m, CurationTest, GuiIndependenceTest)
    %   and only the app coverage floor is checked. It never replaces the
    %   full run that main requires.
    %
    %   REPORT = ciValidate(Shard=K,ShardCount=N) runs only the test classes
    %   that tools/ciShards assigns to shard K of N (balanced by the times
    %   in tools/ciTestTimes.json; every class is in exactly one shard).
    %   Code Analyzer runs in shard 1 only. A shard cannot judge coverage
    %   on its own, so it records the floors as deferred
    %   (CoverageFloorsDeferred) instead of enforcing them, and
    %   summary.json lists the shard's classes and all classes; CI merges
    %   the shards' Cobertura reports and enforces the floors with
    %   tools/mergeCoverage.py. N=1 (default) is the unsharded gate.
    %
    %   See also codeIssues, matlab.unittest.TestSuite.fromFile,
    %       matlab.unittest.plugins.CodeCoveragePlugin
    arguments
        options.Profile {mustBeTextScalar} = ""
        options.Mode {mustBeMember(options.Mode,["current","base-path"])} = "current"
        options.RequirePCT (1,1) {mustBeA(options.RequirePCT,'logical')} = false
        options.RequireStatistics (1,1) {mustBeA(options.RequireStatistics,'logical')} = false
        options.Threads (1,1) {mustBeNumeric,mustBeReal,mustBeFinite, ...
            mustBeInteger,mustBePositive} = 6
        options.CoverageFloors {mustBeMember(options.CoverageFloors,["auto","enforce","report"])} = "auto"
        options.Tests {mustBeMember(options.Tests,["all","app"])} = "all"
        options.Shard (1,1) {mustBeNumeric,mustBeInteger,mustBePositive} = 1
        options.ShardCount (1,1) {mustBeNumeric,mustBeInteger,mustBePositive} = 1
    end
    if options.Shard>options.ShardCount
        error('patworks:ci:InvalidShard','Shard %d does not exist in %d shards.', ...
            options.Shard,options.ShardCount);
    end
    sharded = options.ShardCount>1;
    root = fileparts(fileparts(mfilename('fullpath')));
    originalPath = path;
    originalVisibility = get(groot,'DefaultFigureVisible');
    originalFigures = findall(groot,'Type','figure');
    originalThreads = maxNumCompThreads;
    originalStream = RandStream.getGlobalStream();
    originalState = originalStream.State;
    cleanup = onCleanup(@() restoreSession(originalPath,originalVisibility, ...
        originalFigures,originalThreads,originalStream,originalState)); %#ok<NASGU>
    beforeProducts = ver;
    mode = string(options.Mode);
    removedPaths = strings(0,1);
    if mode=="base-path"
        restoredefaultpath;
        entries = string(strsplit(path,pathsep));
        prefixes = fullfile(string(matlabroot),"toolbox",["stats","parallel","distcomp"]);
        prefixes(end+1) = fullfile(string(matlabroot),"toolbox","shared","statslib");
        remove = false(size(entries));
        normalized = replace(entries,'\','/');
        for index=1:numel(prefixes)
            prefix = replace(string(prefixes(index)),'\','/');
            remove = remove | strcmpi(normalized,prefix) | ...
                startsWith(normalized,prefix+"/",IgnoreCase=true);
        end
        removedPaths = entries(remove).';
        path(strjoin(entries(~remove),pathsep));
        rehash path;
        if ~isempty(which('fitrsvm')) || ~isempty(which('gcp'))
            error('patworks:ci:BasePathIsolationFailed', ...
                'Base-path isolation must hide fitrsvm and gcp.');
        end
    end
    addpath(root,fullfile(root,'tools'),fullfile(root,'tests'),fullfile(root,'examples'));
    set(groot,'DefaultFigureVisible','off');
    maxNumCompThreads(double(options.Threads));
    profile = string(options.Profile);
    if profile==""
        profile = string(version('-release'))+"_"+string(computer('arch'))+"_"+mode;
    end
    if isempty(regexp(profile,'^[A-Za-z0-9][A-Za-z0-9_.-]*$','once')) || contains(profile,"..")
        error('patworks:ci:InvalidProfile', ...
            'Profile must contain only letters, numbers, dots, underscores or hyphens.');
    end
    destination = fullfile(root,'artifacts','ci',profile);
    if ~isfolder(destination), mkdir(destination); end
    summaryFile = fullfile(destination,'summary.json');
    files = struct('Summary',summaryFile,'JUnit',fullfile(destination,'tests.xml'), ...
        'Coverage',fullfile(destination,'coverage.xml'), ...
        'Analysis',fullfile(destination,'code-issues.sarif'));
    availability = struct('PCT',exist('gcp','file')==2 && ...
        license('test','Distrib_Computing_Toolbox'), ...
        'Statistics',exist('fitrsvm','file')==2 && license('test','Statistics_Toolbox'), ...
        'PLSToolbox',~isempty(which('pls')) && ~isempty(which('preprocess')), ...
        'DataSet',exist('isdataset','file')==2);
    report = struct('Profile',profile,'Mode',mode,'Release',version('-release'), ...
        'MATLABVersion',version,'Architecture',computer('arch'), ...
        'DateUTC',string(datetime('now',TimeZone='UTC')), ...
        'Threads',maxNumCompThreads,'Status',"started", ...
        'CallableDependencies',availability, ...
        'ProductsBeforePathRestriction',beforeProducts, ...
        'ProductsAfterPathRestriction',ver, ...
        'RemovedPaths',removedPaths,'PhysicalProductAbsenceVerified',false, ...
        'Artifacts',files);
    try
        if options.RequirePCT && ~availability.PCT || ...
                options.RequireStatistics && ~availability.Statistics
            error('patworks:ci:RequiredProductUnavailable', ...
                'A required optional product is not callable and licensed.');
        end
        if options.Shard==1
            sources = sourceFiles(root);
            issues = codeIssues(sources,CodeAnalyzerConfiguration="factory");
            export(issues,files.Analysis,FileFormat="sarif",SourceRoot=root);
            report.Analysis = struct('Files',numel(issues.Files), ...
                'Errors',nnz(issues.Issues.Severity=="error"), ...
                'Warnings',nnz(issues.Issues.Severity=="warning"), ...
                'Information',nnz(issues.Issues.Severity=="info"));
            if report.Analysis.Errors>0
                error('patworks:ci:AnalysisErrors','Code analysis reported %d errors.',report.Analysis.Errors);
            end
        else
            % The whole source is analysed once per run, in shard 1.
            report.Analysis = struct('RunInShard',1);
            report.Artifacts.Analysis = "";
        end
        testFiles = dir(fullfile(root,'tests','**','*Test.m'));
        paths = sort(string(fullfile({testFiles.folder},{testFiles.name})));
        if options.Tests=="app"
            [~,names] = fileparts(paths);
            keep = startsWith(names,"App") | ismember(names,["CurationTest","GuiIndependenceTest"]);
            paths = paths(keep);
        end
        report.TestSelection = string(options.Tests);
        if isempty(paths)
            error('patworks:ci:NoTests','No explicit test-class files were found.');
        end
        [~,classes] = fileparts(paths);
        classes = reshape(string(classes),1,[]);
        report.Shard = struct('Index',options.Shard,'Count',options.ShardCount, ...
            'AllClasses',classes,'Classes',classes);
        if sharded
            assigned = ciShards(classes,options.ShardCount);
            mine = reshape(assigned==options.Shard,1,[]);
            paths = paths(mine);
            report.Shard.Classes = classes(mine);
            fprintf('Shard %d of %d: %d of %d test classes.\n',options.Shard, ...
                options.ShardCount,numel(paths),numel(classes));
            if isempty(paths)
                error('patworks:ci:NoTests','Shard %d of %d has no test classes.', ...
                    options.Shard,options.ShardCount);
            end
        end
        suites = cell(1,numel(paths));
        for index=1:numel(paths)
            suites{index} = matlab.unittest.TestSuite.fromFile(paths(index));
            if isempty(suites{index})
                error('patworks:ci:EmptyTestClass','Test class %s produced no tests.',paths(index));
            end
        end
        suite = [suites{:}];
        runner = matlab.unittest.TestRunner.withTextOutput;
        runner.addPlugin(matlab.unittest.plugins.DiagnosticsRecordingPlugin());
        runner.addPlugin(matlab.unittest.plugins.XMLPlugin.producingJUnitFormat(files.JUnit));
        format = matlab.unittest.plugins.codecoverage.CoberturaFormat(files.Coverage);
        runner.addPlugin(matlab.unittest.plugins.CodeCoveragePlugin.forFolder( ...
            fullfile(root,'+patworks'),IncludingSubfolders=true,Producing=format));
        % Names the test in which MATLAB hung or crashed; gone after a full run.
        running = fullfile(destination,'running-test.txt');
        runner.addPlugin(RunningTestPlugin(running));
        results = runner.run(suite);
        if isfile(running), delete(running); end
        incomplete = incompleteDetails(results,availability,suite);
        report.Tests = struct('Files',numel(paths),'Discovered',numel(suite), ...
            'ExecutedResults',numel(results),'Passed',nnz([results.Passed]), ...
            'Failed',nnz([results.Failed]),'Incomplete',nnz([results.Incomplete]), ...
            'ExpectedOptionalSkips',nnz([incomplete.ExpectedOptional]), ...
            'KnownBugs',nnz([incomplete.KnownBug]), ...
            'UnexpectedIncomplete',nnz(~[incomplete.ExpectedOptional] & ~[incomplete.KnownBug]), ...
            'FailedNames',string({results([results.Failed]).Name}), ...
            'IncompleteDetails',incomplete(~[incomplete.KnownBug]), ...
            'KnownBugDetails',incomplete([incomplete.KnownBug]));
        document = xmlread(files.Coverage);
        report.LineCoverage = str2double(string(document.getDocumentElement().getAttribute('line-rate')));
        if ~isfinite(report.LineCoverage)
            error('patworks:ci:InvalidCoverage','Coverage report has no finite line rate.');
        end
        report.BranchCoverageMeasured = false;
        [report.NamespaceCoverage,belowFloor] = compareFloors( ...
            namespaceCoverage(files.Coverage),fullfile(root,'tools','coverageFloors.json'));
        if sharded
            fprintf(['\nCoverage of shard %d of %d only; the floors are checked on the ' ...
                'merged report of all shards.'],options.Shard,options.ShardCount);
        end
        printCoverage(report.NamespaceCoverage);
        if options.Tests=="app"
            belowFloor = belowFloor(belowFloor=="app");
        end
        enforceFloors = options.CoverageFloors=="enforce" || ...
            options.CoverageFloors=="auto" && mode=="base-path";
        % A shard defers its floors to the merge of all shards.
        report.CoverageFloorsEnforced = enforceFloors && ~sharded;
        report.CoverageFloorsDeferred = enforceFloors && sharded;
        report.Status = "passed";
        if report.Tests.ExpectedOptionalSkips>0, report.Status = "passed-with-optional-skips"; end
        if report.Tests.Failed>0 || report.Tests.UnexpectedIncomplete>0 || ...
                numel(results)~=numel(suite)
            error('patworks:ci:TestGateFailed', ...
                'CI recorded %d failures and %d unexpected incomplete tests.', ...
                report.Tests.Failed,report.Tests.UnexpectedIncomplete);
        end
        if report.CoverageFloorsEnforced && ~isempty(belowFloor)
            error('patworks:ci:CoverageFloor', ...
                'Line coverage dropped below its floor in: %s (see tools/coverageFloors.json).', ...
                strjoin(belowFloor,', '));
        end
    catch problem
        report.Status = "failed";
        report.ErrorIdentifier = string(problem.identifier);
        report.ErrorMessage = string(problem.message);
        writeSummary(summaryFile,report);
        rethrow(problem);
    end
    writeSummary(summaryFile,report);
    fprintf(['Profile %s: %d passed, %d failed, %d optional skips, %d known bugs; ' ...
        '%.1f%% line coverage.\n'],profile,report.Tests.Passed,report.Tests.Failed, ...
        report.Tests.ExpectedOptionalSkips,report.Tests.KnownBugs,100*report.LineCoverage);
end

function files = sourceFiles(root)
    folders = ["+patworks","examples","skills","buildUtilities","tools","tests"];
    pieces = cell(1,numel(folders)+1);
    for index=1:numel(folders)
        listing = dir(fullfile(root,folders(index),'**','*.m'));
        pieces{index} = string(fullfile({listing.folder},{listing.name}));
    end
    listing = dir(fullfile(root,'*.m'));
    pieces{end} = string(fullfile({listing.folder},{listing.name}));
    files = unique([pieces{:}]);
end

function output = incompleteDetails(results,availability,suite)
    parallelSuite=suite.selectIf(matlab.unittest.selectors.HasTag('Parallel') | ...
        matlab.unittest.selectors.HasTag('PCT'));
    parallelNames=string({parallelSuite.Name});
    windowsSuite=suite.selectIf(matlab.unittest.selectors.HasTag('Windows'));
    windowsNames=string({windowsSuite.Name});
    indices = find([results.Incomplete]);
    output = repmat(struct('Name',"",'ExpectedOptional',false,'KnownBug',false, ...
        'Reason',"",'Diagnostic',""),1,numel(indices));
    for index=1:numel(indices)
        result = results(indices(index)); name = string(result.Name);
        diagnostic = "";
        if isfield(result.Details,'DiagnosticRecord')
            records = result.Details.DiagnosticRecord;
            diagnostic = strjoin(string({records.Report}),newline);
        end
        reason = "";
        knownBug = ~result.Failed && contains(diagnostic,"Known bug:");
        if knownBug
            reason = "Known bug recorded by the test with assumeFail.";
        elseif ~result.Failed
            if ~ispc && ismember(name,windowsNames)
                reason = "This test exercises Windows filesystem or .NET behavior.";
            elseif (ismember(name,parallelNames) || startsWith(name,["ParallelExecutionTest/","ParallelSearchTest/", ...
                    "ParallelPolicyTest/","ParallelAutoSearchTest/","ParallelSVMSearchTest/", ...
                    "ParallelPathSearchTest/","ParallelCrossValidationTest/", ...
                    "ParallelNestedValidationTest/","ParallelImputedCrossValidationTest/", ...
                    "ParallelResamplingTest/","ParallelCVSafetyTest/"])) && ~availability.PCT
                reason = "Parallel Computing Toolbox is not callable/licensed.";
            elseif ~availability.Statistics && (startsWith(name,["MatlabEstimatorTest/","ExplainSVMTest/", ...
                    "ExplainMathWorksTest/","DOEDesignTest/", ...
                    "DOEToolboxParityTest/","ParallelSVMSearchTest/"]) || ...
                    contains(diagnostic,"Statistics and Machine Learning Toolbox"))
                % Any test that skipped by assumption because Statistics is missing.
                reason = "Statistics and Machine Learning Toolbox is not callable/licensed.";
            elseif contains(diagnostic,"Deep Learning Toolbox is not installed and licensed")
                % The optional Deep Learning Toolbox fast path of the neural networks.
                reason = "Deep Learning Toolbox is not installed/licensed.";
            end
        end
        output(index) = struct('Name',name,'ExpectedOptional',reason~="" && ~knownBug, ...
            'KnownBug',knownBug,'Reason',reason,'Diagnostic',diagnostic);
    end
end

function coverage = namespaceCoverage(file)
    % Line coverage per +patworks namespace from the Cobertura report. Only
    % the class-level <lines> are counted (method <lines> repeat them).
    document = xmlread(file);
    classes = document.getElementsByTagName('class');
    names = strings(0,1);
    covered = zeros(0,1);
    total = zeros(0,1);
    for index=0:classes.getLength()-1
        element = classes.item(index);
        namespace = namespaceOf(string(element.getAttribute('filename')));
        [hits,count] = classLines(element);
        position = find(names==namespace,1);
        if isempty(position)
            names(end+1,1) = namespace; %#ok<AGROW>
            covered(end+1,1) = 0; %#ok<AGROW>
            total(end+1,1) = 0; %#ok<AGROW>
            position = numel(names);
        end
        covered(position) = covered(position)+hits;
        total(position) = total(position)+count;
    end
    percent = 100*covered./max(total,1);
    [~,order] = sort(percent);
    coverage = struct('Namespace',cellstr(names(order)),'CoveredLines',num2cell(covered(order)), ...
        'Lines',num2cell(total(order)),'Percent',num2cell(percent(order)), ...
        'Floor',NaN,'BelowFloor',false);
    coverage = reshape(coverage,1,[]);
end

function namespace = namespaceOf(filename)
    % "+patworks/+regression/PLS.m" or "+regression/PLS.m" -> "regression";
    % files directly in +patworks -> "(top-level)".
    filename = replace(filename,"\","/");
    if contains(filename,"+patworks/")
        filename = extractAfter(filename,"+patworks/");
    end
    parts = split(filename,"/");
    if numel(parts)>1 && startsWith(parts(1),"+")
        namespace = extractAfter(parts(1),1);
    else
        namespace = "(top-level)";
    end
end

function [hits,count] = classLines(element)
    hits = 0;
    count = 0;
    child = element.getFirstChild();
    while ~isempty(child)
        if child.getNodeType()==1 && strcmp(char(child.getNodeName()),'lines')
            lineNodes = child.getElementsByTagName('line');
            count = count+lineNodes.getLength();
            for index=0:lineNodes.getLength()-1
                if str2double(string(lineNodes.item(index).getAttribute('hits')))>0
                    hits = hits+1;
                end
            end
        end
        child = child.getNextSibling();
    end
end

function [coverage,below] = compareFloors(coverage,file)
    below = strings(1,0);
    if ~isfile(file)
        return
    end
    decoded = jsondecode(fileread(file));
    floors = decoded.floors;
    for index=1:numel(coverage)
        match = strcmp({floors.namespace},coverage(index).Namespace);
        if any(match)
            coverage(index).Floor = floors(find(match,1)).percent;
            coverage(index).BelowFloor = coverage(index).Percent < coverage(index).Floor;
            if coverage(index).BelowFloor
                below(end+1) = string(coverage(index).Namespace); %#ok<AGROW>
            end
        end
    end
end

function printCoverage(coverage)
    fprintf('\n%-20s %8s %8s %8s %6s\n','Namespace','Lines','Covered','Percent','Floor');
    for index=1:numel(coverage)
        row = coverage(index);
        floorText = '-';
        if isfinite(row.Floor), floorText = sprintf('%d',row.Floor); end
        flag = '';
        if row.BelowFloor, flag = '  BELOW FLOOR'; end
        fprintf('%-20s %8d %8d %7.1f%% %6s%s\n',row.Namespace,row.Lines, ...
            row.CoveredLines,row.Percent,floorText,flag);
    end
    fprintf('\n');
end

function writeSummary(file,report)
    id = fopen(file,'w','n','UTF-8');
    if id<0, error('patworks:ci:ReportWriteFailed','Could not write %s.',file); end
    cleanup = onCleanup(@() fclose(id)); %#ok<NASGU>
    fprintf(id,'%s',jsonencode(report,PrettyPrint=true));
end

function restoreSession(oldPath,visibility,oldFigures,threads,stream,state)
    path(oldPath);
    set(groot,'DefaultFigureVisible',visibility);
    figures = findall(groot,'Type','figure');
    close(figures(~ismember(figures,oldFigures)));
    maxNumCompThreads(threads);
    RandStream.setGlobalStream(stream);
    stream.State = state;
end
