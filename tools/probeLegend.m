function probeLegend(part, parts)
    %probeLegend - Every legend of the app gallery that keeps an old size on Linux
    %   Temporary. Measures each visible legend, measures it again, and
    %   prints those whose size changes.
    states = appGalleryStates();
    states = states([states.Kind] == "app");
    states = reshape(states, 1, []);
    for state = states(part:parts:end)
        try
            app = state.Build(state.Data(), [80 60 1024 768]); %#ok<NASGU>
            fig = findall(groot, 'Type', 'figure');
            exportapp(fig(1), fullfile(tempdir, "a.png"));
            all1 = findall(fig, 'Type', 'legend', 'Visible', 'on');
            before = sizes(all1);
            for k = 1:numel(all1)
                patworks.app.internal.AppTheme.measureLegend(all1(k));
            end
            exportapp(fig(1), fullfile(tempdir, "a.png"));
            after = sizes(all1);
            bad = find(any(abs(before - after) > 1.5, 2));
            fprintf("LEGENDS %-32s %d of %d change\n", state.Name, numel(bad), numel(all1));
            for k = bad.'
                fprintf("  CHANGE %s %s: %s -> %s  %s\n", state.Name, string(all1(k).Axes.Tag), ...
                    mat2str(round(before(k, :))), mat2str(round(after(k, :))), strjoin(string(all1(k).String), " | "));
            end
        catch problem
            fprintf("LEGENDS %s failed: %s\n", state.Name, problem.getReport('extended', 'hyperlinks', 'off'));
        end
        delete(findall(groot, 'Type', 'figure'));
    end
end

function boxes = sizes(all1)
    boxes = zeros(numel(all1), 2);
    for k = 1:numel(all1)
        units = all1(k).Units;
        all1(k).Units = 'pixels';
        boxes(k, :) = all1(k).Position(3:4);
        all1(k).Units = units;
    end
end
