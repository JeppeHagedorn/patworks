function handles = shadeRegions(ax, ranges)
    %shadeRegions - Coral bands over excluded axis ranges (N-by-2, low high)
    handles = gobjects(0, 1);
    if isempty(ranges)
        return
    end
    coral = patworks.plotting.internal.colorRgb(patworks.plotting.Style.ThresholdColor);
    for k = 1:size(ranges, 1)
        handles(end+1, 1) = xregion(ax, min(ranges(k, :)), max(ranges(k, :)), ...
            'FaceColor', coral, 'FaceAlpha', 0.10, 'HandleVisibility', 'off'); %#ok<AGROW>
    end
end
