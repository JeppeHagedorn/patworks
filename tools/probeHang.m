function probeHang(mode, minutes)
    % Temporary probe: repeats the tests in which CI hung.
    addpath(fullfile(pwd,'tools'), fullfile(pwd,'tests'), fullfile(pwd,'examples')); patworks.setup;
    set(groot, 'DefaultFigureVisible', 'off');
    maxNumCompThreads(6);
    folder = fullfile(pwd, 'artifacts', 'probe');
    suite = matlab.unittest.TestSuite.fromFile(fullfile('tests', 'AppPreprocessingTest.m'));
    names = extractAfter(string({suite.Name}), "/");
    last = find(names == "colourValuesMayBeMissingOrConstant");
    if mode == "class"
        suite = suite(1:last);
    else
        suite = repmat(suite(last), 1, 20);
    end
    since = tic; pass = 0;
    while toc(since) < 60 * minutes
        runner = matlab.unittest.TestRunner.withNoPlugins;
        format = matlab.unittest.plugins.codecoverage.CoberturaFormat(fullfile(folder, 'c.xml'));
        runner.addPlugin(matlab.unittest.plugins.CodeCoveragePlugin.forFolder( ...
            fullfile(pwd, '+patworks'), IncludingSubfolders=true, Producing=format));
        runner.addPlugin(RunningTestPlugin(fullfile(folder, 'running-test.txt')));
        results = runner.run(suite);
        pass = pass + 1;
        fprintf('PASS %d: %d tests, %d failed, %.0f s\n', pass, numel(results), nnz([results.Failed]), toc(since));
    end
    fprintf('PROBE-DONE %d passes\n', pass);
end
