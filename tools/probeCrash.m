function probeCrash
    % Temporary probe: repeats the two windows between which MATLAB itself crashed.
    out = getenv('OUT'); here = fileparts(mfilename('fullpath'));
    now_ = @() posixtime(datetime('now', TimeZone='UTC'));
    deadline = str2double(fileread(fullfile(out, 'deadline.txt')));
    until = min(deadline, now_() + 480);   % a fresh MATLAB about every 8 minutes
    if now_() > deadline - 60, return, end
    cd target
    addpath(here, fullfile(pwd, 'tests'), fullfile(pwd, 'examples')); patworks.setup;
    set(groot, 'DefaultFigureVisible', 'off');
    note(out, "START MATLAB " + version + ", PATworks " + patworks.version);
    suite = matlab.unittest.TestSuite.fromFile(fullfile(here, 'ProbePairTest.m'));
    pass = 0;
    while now_() < until
        runner = matlab.unittest.TestRunner.withNoPlugins;
        runner.addPlugin(matlab.unittest.plugins.CodeCoveragePlugin.forFolder(fullfile(pwd, '+patworks'), ...
            IncludingSubfolders=true, Producing=matlab.unittest.plugins.codecoverage.CoberturaFormat(fullfile(tempdir, 'c.xml'))));
        since = tic; results = runner.run(suite); pass = pass + 1;
        note(out, sprintf("PASS %d: %d failed, %.0f s", pass, nnz([results.Failed]), toc(since)));
    end
    note(out, "DONE");
end

function note(out, text)
    id = fopen(fullfile(out, 'passes.txt'), 'a'); fprintf(id, '%s\n', text); fclose(id);
    fprintf('%s\n', text);
end
