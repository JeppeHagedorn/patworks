function report = reportPATworksTests(options)
    %reportPATworksTests - Run the test suite and write a compact report
    %   REPORT = reportPATworksTests runs every discovered test case, like
    %   runPATworksTests, but never stops for input and never errors on
    %   failures. It prints a short summary and writes it to
    %   artifacts/test-report.txt so it can be copied from MATLAB Online
    %   or any interactive session.
    %
    %   Demo walkthroughs run in "echo" mode (PATWORKS_DEMO_STEPS), so
    %   interactive sessions do not pause for Return.
    %
    %   REPORT = reportPATworksTests(Name=PATTERN) runs only tests
    %   whose name contains PATTERN, e.g. Name="Datasets".
    %
    %   REPORT is a struct with fields Passed, Failed, Incomplete, Total,
    %   Seconds, Problems (table) and File.
    %
    %   See also runPATworksTests
    arguments
        options.Name {mustBeTextScalar} = ""
    end
    projectFolder = fileparts(mfilename('fullpath'));
    originalPath = path;
    restorePath = onCleanup(@() path(originalPath));
    previousSteps = getenv("PATWORKS_DEMO_STEPS");
    restoreSteps = onCleanup(@() setenv("PATWORKS_DEMO_STEPS",previousSteps));
    setenv("PATWORKS_DEMO_STEPS","echo");
    addpath(projectFolder,fullfile(projectFolder,'buildUtilities'));

    [~,suite] = strictTestDiscovery(fullfile(projectFolder,'tests'));
    if ~ispc
        suite = suite.selectIf(~matlab.unittest.selectors.HasTag('Windows'));
    end
    pattern = string(options.Name);
    if pattern ~= ""
        suite = suite(contains(string({suite.Name}),pattern));
    end
    scratch = fullfile(projectFolder,'artifacts');
    if ~isfolder(scratch)
        mkdir(scratch);
    end

    runner = matlab.unittest.TestRunner.withNoPlugins;
    runner.addPlugin(matlab.unittest.plugins.DiagnosticsRecordingPlugin);
    started = tic;
    results = runner.run(suite);
    seconds = toc(started);

    failed = [results.Failed];
    incomplete = [results.Incomplete] & ~failed;
    problems = table('Size',[0 3],'VariableTypes',["string","string","string"], ...
        'VariableNames',["Status","Test","Message"]);
    for index = find(failed | incomplete)
        status = "FAIL";
        if incomplete(index)
            status = "SKIP";
        end
        problems(end+1,:) = {status,string(results(index).Name), ...
            firstMessage(results(index))}; %#ok<AGROW>
    end

    summaryLines = [ ...
        sprintf("PATworks test report  %s  MATLAB %s  %s", ...
            string(datetime("now","Format","yyyy-MM-dd HH:mm")),version('-release'),computer); ...
        sprintf("Total %d | passed %d | failed %d | incomplete %d | %.0f s", ...
            numel(results),nnz([results.Passed]),nnz(failed),nnz(incomplete),seconds)];
    if pattern ~= ""
        summaryLines(end+1) = "Filter: " + pattern;
    end
    for row = 1:height(problems)
        summaryLines(end+1) = problems.Status(row) + "  " + problems.Test(row); %#ok<AGROW>
        if problems.Message(row) ~= ""
            summaryLines(end+1) = "      " + problems.Message(row); %#ok<AGROW>
        end
    end
    body = strjoin(summaryLines,newline) + newline;
    file = fullfile(scratch,'test-report.txt');
    writelines(body,file);
    fprintf('\n%s\nReport written to %s\n',body,file);

    report = struct('Passed',nnz([results.Passed]),'Failed',nnz(failed), ...
        'Incomplete',nnz(incomplete),'Total',numel(results), ...
        'Seconds',seconds,'Problems',problems,'File',string(file));
end

function message = firstMessage(result)
    %firstMessage - Diagnostic header plus the lines that follow, at most 900 characters
    message = "";
    if ~isfield(result.Details,'DiagnosticRecord')
        return
    end
    records = result.Details.DiagnosticRecord;
    for record = records(:).'
        reportLines = strtrim(splitlines(string(record.Report)));
        reportLines = reportLines(reportLines ~= "" & ~startsWith(reportLines,["===","---","Stack Information"]));
        start = find(contains(reportLines,["Framework Diagnostic","Error ID","Error using", ...
            "Assumption","Test Diagnostic"],IgnoreCase=true),1);
        if isempty(start)
            start = 1;
        end
        if ~isempty(reportLines)
            message = strjoin(reportLines(start:min(start+12,end))," | ");
            break
        end
    end
    message = regexprep(message,"\s+"," ");
    if strlength(message) > 900
        message = extractBefore(message,898) + "...";
    end
end
