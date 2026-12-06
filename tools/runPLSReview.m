function report = runPLSReview(options)
    %runPLSReview - Run retained native transfer and EPO review contracts
    %   REPORT = runPLSReview runs the analytical native research contracts
    %   on the default MATLAB path. No external model provider is required.
    %
    %   Mode="native" is the default and only supported mode. The retired
    %   Mode="vendor" raises patworks:review:NativeOnly before changing state.
    %   Path isolation checks callable independence, not product removal.
    %
    %   REPORT = runPLSReview(OutputFolder=FOLDER) writes strict discovery,
    %   analysis, JUnit and a result summary into FOLDER. Failures and
    %   incomplete cases fail the run after its report has been written.
    %   Caller folder, path, figures and random stream are restored.
    %
    %   See also matlab.unittest.TestSuite, patworks.setup
    arguments
        options.Mode {mustBeTextScalar,mustBeMember(options.Mode, ...
            ["vendor","native"])} = "native"
        options.OutputFolder {mustBeTextScalar} = ""
    end
    if options.Mode~="native"
        error('patworks:review:NativeOnly', ...
            'External review engines are retired. Use Mode="native" for analytical native contracts.');
    end
    root = fileparts(fileparts(mfilename('fullpath')));
    originalPath = path;
    originalFolder = pwd;
    originalStream = RandStream.getGlobalStream();
    originalState = originalStream.State;
    originalFigures = findall(groot,'Type','figure');
    originalVisibility = get(groot,'DefaultFigureVisible');
    cleanup = onCleanup(@() restoreSession(originalPath,originalFolder, ...
        originalStream,originalState,originalFigures,originalVisibility)); %#ok<NASGU>
    mode = string(options.Mode);
    if mode=="native"
        restoredefaultpath;
        rehash path;
        hidden = ["pls","kennardstone","glsw","ipls"];
        for name=hidden
            if ~isempty(which(char(name)))
                error('patworks:review:IsolationFailed', ...
                    'Native profile must hide vendor function %s.',name);
            end
        end
    end
    testFolder = fullfile(root,'tests','pls_review');
    addpath(root,testFolder);
    set(groot,'DefaultFigureVisible','off');
    destination = string(options.OutputFolder);
    if destination==""
        destination = fullfile(root,'artifacts','pls_review',mode);
    end
    if ~isfolder(destination), mkdir(destination); end
    files = dir(fullfile(testFolder,'**','*Test.m'));
    paths = sort(string(fullfile({files.folder},{files.name})));
    if isempty(paths)
        error('patworks:review:NoTests','No research test classes were found.');
    end
    report = struct('SchemaVersion',1,'Mode',mode, ...
        'MATLABVersion',version,'Release',version('-release'), ...
        'Architecture',computer('arch'), ...
        'DateUTC',string(datetime('now',TimeZone='UTC')), ...
        'ProductionFeatureChanges',false,'Status',"started");
    try
        vendor = struct('Required',false,'Version',"", ...
            'CallableIsolationVerified',true);
        report.Vendor = vendor;
        suites = cell(1,numel(paths));
        for index=1:numel(paths)
            suites{index} = matlab.unittest.TestSuite.fromFile(paths(index));
            if isempty(suites{index})
                error('patworks:review:EmptyClass', ...
                    'Test file %s produced no cases.',paths(index));
            end
        end
        suite = [suites{:}];
        names = string({suite.Name});
        if numel(unique(names))~=numel(names)
            error('patworks:review:DuplicateTests','Test names must be unique.');
        end
        report.Discovery = struct('Files',numel(paths), ...
            'Cases',numel(suite),'StrictDiscoveryPassed',true,'Names',names);
        if mode=="native"
            suite = suite.selectIf(matlab.unittest.selectors.HasTag('PLSReviewNative'));
        end
        if isempty(suite)
            error('patworks:review:EmptySelection','No tests match this profile.');
        end
        sources = dir(fullfile(testFolder,'**','*.m'));
        sourcePaths = string(fullfile({sources.folder},{sources.name}));
        library = dir(fullfile(root,'+patworks','**','*'));
        library = library(~[library.isdir]);
        libraryPaths = string(fullfile({library.folder},{library.name}));
        evidencePaths = sort([sourcePaths(:);libraryPaths(:); ...
            string(mfilename('fullpath'))+".m"]);
        report.SourceEvidence = captureEvidence(evidencePaths,root);
        issues = codeIssues([sourcePaths,string(mfilename('fullpath'))+".m"], ...
            CodeAnalyzerConfiguration="factory");
        export(issues,fullfile(destination,'analysis.sarif'), ...
            FileFormat="sarif",SourceRoot=root);
        report.Analysis = struct('Files',numel(issues.Files), ...
            'Errors',nnz(issues.Issues.Severity=="error"), ...
            'Warnings',nnz(issues.Issues.Severity=="warning"));
        if report.Analysis.Errors>0
            error('patworks:review:AnalysisErrors','Code analysis found errors.');
        end
        runner = matlab.unittest.TestRunner.withTextOutput;
        runner.addPlugin(matlab.unittest.plugins.DiagnosticsRecordingPlugin());
        runner.addPlugin(matlab.unittest.plugins.XMLPlugin.producingJUnitFormat( ...
            fullfile(destination,'tests.xml')));
        results = runner.run(suite);
        report.SourceUnchangedDuringRun = isequal(report.SourceEvidence, ...
            captureEvidence(evidencePaths,root));
        report.Tests = struct('Selected',numel(suite), ...
            'Results',numel(results),'Passed',nnz([results.Passed]), ...
            'Failed',nnz([results.Failed]),'Incomplete',nnz([results.Incomplete]), ...
            'DurationSeconds',sum([results.Duration]), ...
            'FailedNames',string({results([results.Failed]).Name}), ...
            'IncompleteNames',string({results([results.Incomplete]).Name}), ...
            'Names',string({results.Name}));
        report.Status = "passed";
        if ~report.SourceUnchangedDuringRun
            error('patworks:review:SourcesChanged','Source files changed during testing.');
        end
        if numel(results)~=numel(suite) || any([results.Failed]) || any([results.Incomplete])
            error('patworks:review:TestGateFailed', ...
                '%d failures and %d incomplete research tests.', ...
                report.Tests.Failed,report.Tests.Incomplete);
        end
    catch problem
        report.Status = "failed";
        report.ErrorIdentifier = string(problem.identifier);
        report.ErrorMessage = string(problem.message);
        writeReport(fullfile(destination,'summary.json'),report);
        rethrow(problem);
    end
    writeReport(fullfile(destination,'summary.json'),report);
    disp(report.Tests);
end

function evidence = captureEvidence(files,root)
    evidence = repmat(struct('Path',"",'SHA256',""),numel(files),1);
    for index=1:numel(files)
        file = files(index);
        id = fopen(file,'rb');
        if id<0
            error('patworks:review:ReadFile','Cannot read evidence file %s.',file);
        end
        cleanup = onCleanup(@() fclose(id));
        bytes = fread(id,inf,'*uint8');
        digest = java.security.MessageDigest.getInstance('SHA-256');
        digest.update(typecast(bytes,'int8'));
        hash = string(lower(reshape(dec2hex( ...
            typecast(digest.digest(),'uint8'),2).',1,[])));
        relative = extractAfter(file,strlength(string(root))+1);
        evidence(index) = struct('Path',replace(relative,'\','/'),'SHA256',hash);
        clear cleanup
    end
end

function writeReport(file,report)
    id = fopen(file,'w','n','UTF-8');
    if id<0
        error('patworks:review:ReportWriteFailed','Cannot write review summary.');
    end
    cleanup = onCleanup(@() fclose(id)); %#ok<NASGU>
    fprintf(id,'%s\n',jsonencode(report,PrettyPrint=true));
end

function restoreSession(originalPath,originalFolder,stream,state,figures,visibility)
    newFigures = setdiff(findall(groot,'Type','figure'),figures);
    delete(newFigures);
    set(groot,'DefaultFigureVisible',visibility);
    RandStream.setGlobalStream(stream);
    stream.State = state;
    cd(originalFolder);
    path(originalPath);
end
