function colors = getColorsFromLabels(labels,colormap)
    %getColorsFromLabels - Give each sample the color of its group
    %   RGBA = patworks.plotting.getColorsFromLabels(LABELS) returns one RGBA
    %   row per label: the sorted unique labels get the tab10 colors in turn
    %   (repeating after ten). Lower-level helper used by the plotting
    %   classes and the inspectors.
    %
    %   Inputs:
    %       LABELS   - vector of group labels (numbers, text or categorical)
    %       COLORMAP - colormap name (default 'tab10')
    %
    %   Example:
    %       rgba = patworks.plotting.getColorsFromLabels(["B" "A" "B" "C"])
    %
    %   See also Style, ScoresPlot
    arguments
        labels {mustBeVector,mustBeNonempty}
        colormap = 'tab10'
    end
    info = patworks.plotting.internal.coloring(labels,numel(labels),'categorical',colormap);
    colors = [info.Colors ones(numel(labels),1)];
end
