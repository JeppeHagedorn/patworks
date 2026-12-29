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
            "theIdleTimerNeverUpdatesAPlot", "colouringHoldsTheIdleTimer", "aPromptLeavesNothingToSettle", "timersWaitForALegend"]));
    else
        suite = repmat(suite(last), 1, 20);
    end
    since = tic; pass = 0;
    if mode == "legend"
        X = cumsum(randn(60, 200), 2); y = randn(60, 1); high = zeros(1, 7);
        while toc(since) < 60 * 12
            for budget = [1000 1e6]           % density views, and lines from the start
                app = patworks.app.Preprocessing(X, y, Steps="MeanCenter", LineBudget=budget, IdleDelay=0.3, Visible="off");
                k = 1 + 3 * (budget > 1e5);
                high(k) = high(k) + tooHigh(app); pause(3);
                high(k+1) = high(k+1) + tooHigh(app);
                if k == 1
                    app.addStep("SNV"); drawnow; pause(2.5); high(3) = high(3) + tooHigh(app);
                else
                    app.highlightSpectrum(5); high(6) = high(6) + tooHigh(app); pause(1); high(7) = high(7) + tooHigh(app);
                end
                delete(app);
            end
            pass = pass + 1;
        end
        fprintf('LEGENDS %s: %d windows of 2 legends each; density: opened %d, settled %d, edited and settled %d; lines: opened %d, later %d, selected %d, later %d\n', getenv('V'), pass, high);
        return
    end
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
    pause(1);
    patworks.app.internal.tracePoint(char("after the script: " + app.Views.Processed.Mode));
end

function n = tooHigh(app)
    n = 0;
    for v = {app.Views.Raw, app.Views.Processed}
        box = getpixelposition(v{1}.Axes.Legend); n = n + (box(4) > 30);
    end
end
