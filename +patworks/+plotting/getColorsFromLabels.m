function colors = getColorsFromLabels(labels,colormap)
    %getColorsFromLabels - Map sorted unique labels to categorical colors
    %   RGBA = getColorsFromLabels(LABELS) returns an N-by-4 RGBA matrix
    %   using tab10 in sorted category order, cycling after ten categories.
    %
    %   RGBA = getColorsFromLabels(LABELS,MAP) selects another colormap.
    %
    %   See also Style, ScoresPlot
    arguments
        labels {mustBeVector,mustBeNonempty}
        colormap = 'tab10'
    end
    info = patworks.plotting.internal.coloring(labels,numel(labels),'categorical',colormap);
    colors = [info.Colors ones(numel(labels),1)];
end
