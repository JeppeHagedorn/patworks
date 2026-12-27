function settleStress(seconds, seed)
    % Temporary: the idle timer fires during the first export of a new window.
    data = appGallery.syntheticSpectra(500, 2000);
    stream = RandStream('mt19937ar', 'Seed', seed);
    T = @patworks.app.internal.tracePoint;
    started = tic; opens = 0; file = fullfile(tempdir, "s.png");
    while toc(started) < seconds
        app = patworks.app.Preprocessing(data, Steps=["MSC", "SavGol"], IdleDelay=0.3, ...
            Position=[80 60 1024 768], Visible="off");
        opens = opens + 1;
        T("edit"); setOption(app, 2, "Window", 15);
        pause(0.28 * rand(stream));
        T("export"); exportapp(app.Figure, file); T("exported");
        pause(0.7);
        fprintf("  after: %s %s\n", app.Views.Raw.Mode, app.Views.Processed.Mode);
        delete(app);
        fprintf("OPENS %d after %.0f s\n", opens, toc(started));
    end
    % The other timers: a window exported straight after it opened.
    d = patworks.datasets.load("beer"); since = tic; quick = 0;
    while toc(since) < 40
        app = patworks.app.Preprocessing(d, Visible="off");
        T("quick export"); exportapp(app.Figure, file); T("exported"); delete(app); quick = quick + 1;
        wb = patworks.app.Workbench(d, Visible="off");
        T("quick export wb"); exportapp(wb.Figure, file); T("exported"); delete(wb); quick = quick + 1;
    end
    fprintf("QUICK %d\n", quick);
    fprintf("TOTAL %d openings, no freeze\n", opens);
end
