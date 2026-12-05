function plan = buildfile
    %BUILDFILE - Check, test, report coverage and package the native toolbox
    %   BUILDTOOL runs code analysis and the complete test suite, then
    %   reports statement coverage. BUILDTOOL PACKAGE additionally builds
    %   an allowlisted .mltbx preview under release. Packaging never installs
    %   an add-on, copies external source trees or publishes a release.
    %
    %   See also buildtool, matlab.buildtool.tasks.TestTask
    import matlab.buildtool.tasks.CodeIssuesTask
    import matlab.buildtool.tasks.TestTask
    plan = buildplan(localfunctions);
    source = ["+patworks","examples","skills","buildUtilities","tests", ...
        "tools/buildToolbox.m","setup.m","buildfile.m"];
    if isfile('GettingStarted.m')
        source(end+1) = "GettingStarted.m";
    end
    releaseHelpers = ["tools/ciValidate.m","tools/verifyAddonLifecycle.m","tools/verifyR2026bAddonLifecycle.m", ...
        "tools/verifyTestDiscovery.m","tools/smokePackagedToolbox.m","tools/validateRelease.m", ...
        "tools/buildLearn.m","tools/buildExtendedLearn.m","tools/auditNames.m", ...
        "tools/verifyInnerRelationsDemo.m","tools/verifyExpansionDemos.m", ...
        "tools/benchmarkModelExpansion.m","tools/verifyFocusedDemo.m", ...
        "tools/validateUsageSkill.m","tools/benchmarkPriorityWorkflows.m", ...
        "tools/verifyParallelDemos.m","tools/verifyNativeModels.m", ...
        "tools/verifyNativeModelPools.m","tools/benchmarkNativeModels.m"];
    source = [source,releaseHelpers(isfile(releaseHelpers))];
    % Analyzer advisories are retained in SARIF; syntax/errors fail the gate.
    plan("check") = CodeIssuesTask(source,ErrorThreshold=0, ...
        WarningThreshold=Inf,Results="artifacts/build/code-issues.sarif");
    files = dir(fullfile(plan.RootFolder,'tests','**','*Test.m'));
    tests = string(fullfile({files.folder},{files.name}));
    % Strict discovery prevents MATLAB's warning-only invalid-file policy
    % from silently dropping a malformed or empty test class.
    plan("discovery").Dependencies = "check";
    plan("test") = TestTask(tests,SourceFiles="+patworks", ...
        Dependencies="discovery",TestResults="artifacts/build/tests.xml", ...
        CodeCoverageResults="artifacts/build/coverage.xml");
    plan("coverage").Dependencies = "test";
    plan("package").Dependencies = "coverage";
    plan.DefaultTasks = ["check","test","coverage"];
end

function discoveryTask(context)
    %discoveryTask - Require every explicit test file to produce cases
    originalPath = path;
    cleanup = onCleanup(@() path(originalPath)); %#ok<NASGU>
    addpath(fullfile(context.Plan.RootFolder,'buildUtilities'));
    report = strictTestDiscovery(fullfile(context.Plan.RootFolder,'tests'), ...
        ReportFile=fullfile(context.Plan.RootFolder,'artifacts','build','discovery.json'));
    context.log(sprintf('Strict discovery: %d files, %d cases.',report.TestFiles,report.Tests));
end

function coverageTask(context)
    %coverageTask - Report coverage produced by the test task
    file = fullfile(context.Plan.RootFolder,'artifacts','build','coverage.xml');
    context.assertTrue(isfile(file),'The test task did not create its coverage report.');
    document = xmlread(file);
    root = document.getDocumentElement();
    rate = str2double(string(root.getAttribute('line-rate')));
    context.assertTrue(isfinite(rate),'The coverage report has no finite line-rate.');
    context.log(sprintf('Statement/line coverage reported by MATLAB: %.1f%%',100*rate));
    context.log('Coverage is reported; no unmeasured threshold is claimed.');
end

function packageTask(context)
    %packageTask - Build the preview after the quality gates succeed
    oldPath = path;
    cleanup = onCleanup(@() path(oldPath));
    addpath(fullfile(context.Plan.RootFolder,'tools'));
    report = buildToolbox();
    context.assertTrue(isfile(report.OutputFile),'The toolbox artifact is missing.');
    context.assertTrue(report.Bytes>0,'The toolbox artifact is empty.');
    context.log(sprintf('Local preview: %s (%d bytes)',report.OutputFile,report.Bytes));
end
