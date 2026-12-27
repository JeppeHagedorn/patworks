function [handles, labels, bar] = drawSpectra(ax, axis, X, spec)
    %drawSpectra - Spectra as lines, coloured by a colorSpec
    %   One plot call per group keeps thousands of spectra fast. Returns one
    %   legend handle per group (categorical) and the colorbar (continuous).
    %   Spectra with a missing ColorBy value are light grey: the "(missing)"
    %   group (categorical) or grey lines (continuous).
    arguments
        ax
        axis (1,:) double
        X double
        spec (1,1) struct
    end
    S = patworks.plotting.Style;
    % Many spectra: thin, translucent lines so overlaps show density.
    % A handful (e.g. observed vs. corrected vs. truth): solid and readable.
    few = size(X, 1) <= 12;
    width = 0.9;
    alpha = 0.55;
    if few
        width = 1.5;
        alpha = 1;
    end
    handles = gobjects(0, 1);
    labels = strings(0, 1);
    bar = [];
    switch spec.Kind
        case "categorical"
            extra = 0;
            names = patworks.plot.internal.groupNames(spec.Groups, spec.Label);
            for k = 1:numel(spec.Groups)
                % The palette position counts empty groups too (as drawPoints).
                index = extra + 1;
                if ~patworks.plot.internal.isStandardRole(spec.Groups(k))
                    extra = extra + 1;
                end
                mask = spec.Values == spec.Groups(k);
                if ~any(mask)
                    continue
                end
                color = patworks.plot.internal.roleStyle(spec.Groups(k), index, spec.Groups);
                lines = plot(ax, axis, X(mask, :).', 'Color', [color alpha], 'LineWidth', width);
                set(lines(2:end), 'HandleVisibility', 'off');
                lines(1).DisplayName = names(k);
                handles(end+1, 1) = lines(1); %#ok<AGROW>
                labels(end+1, 1) = names(k); %#ok<AGROW>
            end
        case "continuous"
            values = spec.Values;
            lines = plot(ax, axis, X.', 'LineWidth', width);
            map = patworks.plotting.internal.colorMap('viridis');
            low = min(values); high = max(values);
            if high > low
                position = round(1 + (values - low) / (high - low) * (size(map, 1) - 1));
            else
                position = ones(size(values));
                position(~isfinite(values)) = NaN;   % still missing when all present values are equal
            end
            absent = ~isfinite(position);
            position(absent) = 1;
            colors = [map(position, :), repmat(min(1, alpha + 0.05), numel(values), 1)];
            % Missing values are grey, never the darkest (lowest) viridis colour.
            colors(absent, 1:3) = repmat(patworks.plot.internal.missingColor(), nnz(absent), 1);
            set(lines, {'Color'}, num2cell(colors, 2));
            colormap(ax, map);
            if high > low
                clim(ax, [low high]);
            end
            bar = colorbar(ax);
            bar.Label.String = spec.Label;
            bar.Label.Interpreter = 'none';
            bar.FontSize = S.ColorbarFontSize;
            handles = lines;
        otherwise
            color = patworks.plot.internal.roleStyle("calibration", 1);
            if ~few
                alpha = min(0.7, max(0.15, 12 / max(1, size(X, 1))));
            end
            handles = plot(ax, axis, X.', 'Color', [color alpha], 'LineWidth', width);
    end
end
