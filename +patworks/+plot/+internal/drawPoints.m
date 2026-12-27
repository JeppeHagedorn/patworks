function [handles, labels, bar] = drawPoints(ax, x, y, spec, ids, options)
    %drawPoints - Scatter coloured by a colorSpec, with sample data tips
    %   [H,LABELS,CB] = drawPoints(AX,X,Y,SPEC,IDS) draws one scatter per
    %   group (categorical), one viridis-coloured scatter (continuous) or one
    %   plain scatter (none). LABELS are legend entries for H; CB is the
    %   colorbar (or empty). IDS are sample identifiers for the data tips.
    %   Groups that are only numbers are named with the label of SPEC
    %   ("Instrument 1").
    %   Samples with a missing ColorBy value are drawn as a light grey
    %   "(missing)" series with its own legend entry, never left out.
    arguments
        ax
        x (:,1) double
        y (:,1) double
        spec (1,1) struct
        ids (:,1)
        options.XLabel (1,1) string = "x"
        options.YLabel (1,1) string = "y"
        options.Muted (:,1) logical = false(0,1)
    end
    S = patworks.plotting.Style;
    common = {'filled', 'MarkerFaceAlpha', S.MarkerAlpha, ...
        'MarkerEdgeColor', [1 1 1], 'LineWidth', 0.4};
    ids = string(ids);
    handles = gobjects(0, 1);
    labels = strings(0, 1);
    bar = [];
    switch spec.Kind
        case "categorical"
            extra = 0;
            names = groupNames(spec);
            for k = 1:numel(spec.Groups)
                % The palette position counts empty groups too: a group keeps
                % its colour when the rows of another group are left out.
                index = extra + 1;
                if ~isStandardRole(spec.Groups(k))
                    extra = extra + 1;
                end
                mask = spec.Values == spec.Groups(k);
                if ~any(mask)
                    continue
                end
                [color, marker] = patworks.plot.internal.roleStyle(spec.Groups(k), ...
                    index, spec.Groups);
                area = S.MarkerSize;
                if any(marker == 'ph')
                    area = 2.5 * area;   % a star fills little of its area
                end
                h = scatter(ax, x(mask), y(mask), area, color, marker, common{:}, ...
                    'DisplayName', names(k));
                tips(h, ids(mask), options, spec.Label, spec.Groups(k));
                handles(end+1, 1) = h; %#ok<AGROW>
                labels(end+1, 1) = names(k); %#ok<AGROW>
            end
        case "continuous"
            % Samples without a value are drawn grey (a NaN colour would hide them).
            absent = ~isfinite(spec.Values);
            h = scatter(ax, x(~absent), y(~absent), S.MarkerSize, spec.Values(~absent), 'o', common{:});
            colormap(ax, patworks.plotting.internal.colorMap('viridis'));
            bar = colorbar(ax);
            bar.Label.String = spec.Label;
            bar.Label.Interpreter = 'none';
            bar.FontSize = S.ColorbarFontSize;
            tips(h, ids(~absent), options, spec.Label, spec.Values(~absent));
            handles = h;
            if any(absent)
                [grey, missingLabel] = patworks.plot.internal.missingColor();
                seriesLabel = spec.Label;
                if strlength(seriesLabel) == 0
                    seriesLabel = "Samples";
                end
                h.DisplayName = seriesLabel;
                missingPoints = scatter(ax, x(absent), y(absent), S.MarkerSize, grey, 'o', ...
                    common{:}, 'DisplayName', missingLabel);
                tips(missingPoints, ids(absent), options, "", []);
                handles = [h; missingPoints];
                labels = [seriesLabel; missingLabel];
            end
        otherwise
            [color, marker] = patworks.plot.internal.roleStyle("calibration", 1);
            h = scatter(ax, x, y, S.MarkerSize, color, marker, common{:});
            tips(h, ids, options, "", []);
            handles = h;
    end
end

function names = groupNames(spec)
    % A bare number says nothing in a legend: put the label before it.
    names = spec.Groups;
    [~, missingLabel] = patworks.plot.internal.missingColor();
    known = names ~= missingLabel;
    if strlength(spec.Label) > 0 && any(known) && ~any(isnan(str2double(names(known))))
        names(known) = spec.Label + " " + names(known);
    end
end

function tips(h, ids, options, valueLabel, values)
    rows = {"Sample", ids};
    if strlength(valueLabel) > 0 && ~isempty(values)
        rows(end+1, :) = {valueLabel, values};
    end
    patworks.plotting.internal.attachDataTips(h, rows, ...
        XLabel=options.XLabel, YLabel=options.YLabel);
end

function tf = isStandardRole(name)
    tf = any(lower(string(name)) == ["calibration","train","training","cal", ...
        "test","prediction","external","validation","val"]);
end
