function report=validateUsageSkill()
    %validateUsageSkill - Exercise the portable usage examples
    %   REPORT = validateUsageSkill runs the recipe acceptance suite and
    %   checks the optional SVM path with Statistics hidden. Reports stay
    %   in artifacts/skills; no add-on or personal skill is installed.
    %
    %   See also matlab.unittest.TestSuite, patworksRecipe
    root=fileparts(fileparts(mfilename('fullpath')));
    originalPath=path;
    stream=RandStream.getGlobalStream(); state=stream.State;
    cleanup=onCleanup(@() restoreState(originalPath,stream,state)); %#ok<NASGU>
    addpath(root,fullfile(root,'skills','patworks-matlab','scripts'));
    output=fullfile(root,'artifacts','skills');
    if ~isfolder(output), mkdir(output); end
    testFile=fullfile(root,'tests','SkillRecipesTest.m');
    recipe=fullfile(root,'skills','patworks-matlab','scripts','patworksRecipe.m');
    issues=codeIssues([string(recipe),string(testFile),string(mfilename('fullpath'))+".m"], ...
        CodeAnalyzerConfiguration='factory');
    export(issues,fullfile(output,'analysis.sarif'),FileFormat='sarif',SourceRoot=root);
    report=struct('Passed',false,'MATLABVersion',string(version), ...
        'Release',string(version('-release')),'DateUTC', ...
        string(datetime('now',TimeZone='UTC')), ...
        'AnalysisErrors',nnz(issues.Issues.Severity=="error"), ...
        'AnalysisWarnings',nnz(issues.Issues.Severity=="warning"));
    assert(report.AnalysisErrors==0,'patworks:skill:Analysis','Recipe analysis failed.');
    suite=matlab.unittest.TestSuite.fromFile(testFile);
    assert(numel(suite)==10,'patworks:skill:Discovery','Expected ten recipe checks.');
    runner=matlab.unittest.TestRunner.withTextOutput;
    runner.addPlugin(matlab.unittest.plugins.XMLPlugin.producingJUnitFormat( ...
        fullfile(output,'tests.xml')));
    results=runner.run(suite);
    report.Tests=numel(results); report.Successful=nnz([results.Passed]);
    report.Failed=nnz([results.Failed]); report.Incomplete=nnz([results.Incomplete]);
    report.FailedNames=string({results([results.Failed]).Name});
    assert(all([results.Passed]),'patworks:skill:Tests','Recipe acceptance failed.');
    paths=string(strsplit(path,pathsep));
    normalized=replace(lower(paths),'\','/');
    stats=replace(lower(string(fullfile(matlabroot,'toolbox','stats'))),'\','/');
    path(strjoin(paths(~(normalized==stats | startsWith(normalized,stats+"/"))),pathsep));
    assert(isempty(which('fitrsvm')),'patworks:skill:Isolation','Statistics remains callable.');
    optional=suite(endsWith(string({suite.Name}),"/svmCapabilityIsExplicitEvenWhenUnavailable"));
    runner=matlab.unittest.TestRunner.withTextOutput;
    runner.addPlugin(matlab.unittest.plugins.XMLPlugin.producingJUnitFormat( ...
        fullfile(output,'optional_hidden_tests.xml')));
    hidden=runner.run(optional);
    report.OptionalHidden=struct('Tests',numel(hidden),'Passed',all([hidden.Passed]), ...
        'FitRSVMCallable',false,'PhysicalProductAbsenceVerified',false);
    assert(numel(hidden)==1 && all([hidden.Passed]), ...
        'patworks:skill:Optional','Unavailable-SVM recipe check failed.');
    report.Passed=true;
    file=fopen(fullfile(output,'validation.json'),'w','n','UTF-8');
    assert(file>=0,'patworks:skill:Report','Cannot write recipe report.');
    closeFile=onCleanup(@() fclose(file)); %#ok<NASGU>
    fprintf(file,'%s\n',jsonencode(report,PrettyPrint=true));
    fprintf('Usage skill: %d passed; optional-provider check passed.\n',report.Successful);
end

function restoreState(originalPath,stream,state)
    path(originalPath); RandStream.setGlobalStream(stream); stream.State=state;
end
