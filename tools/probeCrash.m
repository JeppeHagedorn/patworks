function probeCrash
    % Temporary probe: repeats the tests in which MATLAB itself crashed.
    v = string(getenv('V')); out = getenv('OUT');
    deadline = str2double(fileread(fullfile(out, 'deadline.txt')));
    if posixtime(datetime('now', TimeZone='UTC')) > deadline - 60, return, end
    cd target
    addpath(fullfile(pwd, 'tests'), fullfile(pwd, 'examples')); patworks.setup;
    set(groot, 'DefaultFigureVisible', 'off');
    note(out, "START MATLAB " + version + ", PATworks " + patworks.version);
    if startsWith(v, "ipad")
        suite = matlab.unittest.TestSuite.fromFile(fullfile('tests', 'IpadCheckTest.m'));
        suite = suite(contains(string({suite.Name}), "opensEveryWindow"));
    else
        suite = matlab.unittest.TestSuite.fromFile(fullfile('tests', 'AppLayoutStabilityTest.m'));
    end
    pass = 0;
    while posixtime(datetime('now', TimeZone='UTC')) < deadline
        runner = matlab.unittest.TestRunner.withNoPlugins;
        runner.addPlugin(matlab.unittest.plugins.CodeCoveragePlugin.forFolder(fullfile(pwd, '+patworks'), ...
            IncludingSubfolders=true, Producing=matlab.unittest.plugins.codecoverage.CoberturaFormat(fullfile(tempdir, 'c.xml'))));
        since = tic; results = runner.run(suite); pass = pass + 1;
        note(out, sprintf("PASS %d: %d tests, %d failed, %.0f s", pass, numel(results), nnz([results.Failed]), toc(since)));
    end
    note(out, "DONE");
end

function note(out, text)
    id = fopen(fullfile(out, 'passes.txt'), 'a'); fprintf(id, '%s\n', text); fclose(id);
    fprintf('%s\n', text);
end
