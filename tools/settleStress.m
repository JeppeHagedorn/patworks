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
    fprintf("TOTAL %d openings, no freeze\n", opens);
end
