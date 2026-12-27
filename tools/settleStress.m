function settleStress(minutes, seed)
    % Temporary: the idle timer fires while MATLAB exports, draws, resizes or closes a window.
    data = appGallery.syntheticSpectra(500, 2000);
    stream = RandStream('mt19937ar', 'Seed', seed);
    started = tic; cycles = 0; opens = 0; file = fullfile(tempdir, "s.png");
    while toc(started) < 60 * minutes
        app = patworks.app.Preprocessing(data, Steps=["MSC", "SavGol"], IdleDelay=0.3, ...
            Position=[80 60 1024 768], Visible="off");
        opens = opens + 1;
        for k = 1:12
            step("edit"); setOption(app, 2, "Window", 13 + 2 * mod(k, 4));
            pause(0.35 * rand(stream));
            step("export"); exportapp(app.Figure, file);
            if mod(k, 4) == 0
                step("resize"); app.Figure.Position(3) = 1024 + 40 * mod(k / 4, 2); drawnow;
            end
            step("export 2"); exportapp(app.Figure, file); step("exported");
            cycles = cycles + 1;
        end
        setOption(app, 2, "Window", 11); pause(0.35 * rand(stream));
        step("delete"); delete(app); step("deleted");
        fprintf("CYCLES %d OPENS %d after %.0f s\n", cycles, opens, toc(started));
    end
    fprintf("TOTAL %d cycles, %d openings, no freeze\n", cycles, opens);
end

function step(text)
    fprintf("  T %.2f %s\n", toc(uint64(0)), text);
end
