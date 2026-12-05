function colors = sampleColors(values,map)
    %sampleColors - Apply Matplotlib's discrete colormap lookup convention
    values = double(values(:));
    indices = min(max(floor(values*size(map,1))+1,1),size(map,1));
    colors = map(indices,:);
end
