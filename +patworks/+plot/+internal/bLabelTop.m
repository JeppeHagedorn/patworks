function handles = bLabelTop(ax, x, y, ids, severity, count)
    %bLabelTop - Label the COUNT samples with the largest positive SEVERITY
    %   SEVERITY > 0 marks candidates (e.g. value / limit - 1 above a limit).
    %   Labels are SampleIDs placed just above each point in data units.
    handles = gobjects(0, 1);
    candidates = find(severity > 0 & isfinite(severity));
    if isempty(candidates) || count <= 0
        return
    end
    [~, order] = sort(severity(candidates), 'descend');
    chosen = candidates(order(1:min(count, numel(order))));
    S = patworks.plotting.Style;
    ids = string(ids);
    for k = reshape(chosen, 1, [])
        handles(end+1, 1) = text(ax, x(k), y(k), " " + ids(k), ...
            'VerticalAlignment', 'bottom', 'HorizontalAlignment', 'left', ...
            'FontSize', S.AnnotationFontSize, 'FontName', S.FontName, ...
            'Interpreter', 'none', 'Color', [0.25 0.25 0.25], 'Clipping', 'on'); %#ok<AGROW>
    end
end
