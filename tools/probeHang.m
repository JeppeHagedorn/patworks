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
    elseif mode == "idle"
        suite = suite(ismember(names, ["idleCoordinatorSettlesTheWindowOnce", "timersWaitForAnExportToEnd", ...
            "timersWaitForAnotherWindow", "theIdleTimerWaitsForTheEndOfCode", "colouringHoldsTheIdleTimer", ...
            "aPromptLeavesNothingToSettle", "timersWaitForALegend", "aTimerRestsAfterSomethingWasDrawn"]));
    else
        suite = repmat(suite(last), 1, 20);
    end
    since = tic; pass = 0;
    if mode == "script"
        X = cumsum(randn(12, 61), 2);
        while toc(since) < 60 * minutes
            drawBesideAWindow(X); pass = pass + 1;
            if mod(pass, 20) == 0, fprintf('PASS %d, %.0f s\n', pass, toc(since)); end
        end
        fprintf('PROBE-DONE %d passes\n', pass);
        return
    end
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

function drawBesideAWindow(X)
    % A user's script: its own figures, while the timer of a window is due.
    file = fopen(fullfile(pwd, 'artifacts', 'probe', 'running-test.txt'), 'w'); fprintf(file, 'script'); fclose(file);
    app = patworks.app.Preprocessing(X, Steps="MeanCenter", LineBudget=100, IdleDelay=0.2, Visible="off");
    done = onCleanup(@() delete(app));
    app.addStep("SNV");
    fig = uifigure(Visible='off');
    t = tiledlayout(fig, 2, 1);
    a = nexttile(t); plot(a, X.', DisplayName='x'); xlabel(a, 'x'); title(a, 'one');
    patworks.app.internal.tracePoint('script drawnow 1');
    drawnow;
    b = nexttile(t); plot(b, X.'); ylabel(b, 'y'); colorbar(b);
    patworks.app.internal.tracePoint('script drawnow 2');
    drawnow;
    set([a b], 'FontSize', 14); box(a, 'on');
    patworks.app.internal.tracePoint('script drawnow 3');
    drawnow;
    a.XLim = [2 9]; text(b, 3, 0, 'text');
    patworks.app.internal.tracePoint('script drawnow 4');
    drawnow;
    patworks.app.internal.tracePoint('script done');
    delete(fig);
    letTimersRun(app.Figure, 1.5);     % now the timer may draw
    patworks.app.internal.tracePoint(char("after the script: " + app.Views.Processed.Mode));
end
