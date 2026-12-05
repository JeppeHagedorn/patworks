function baseline = lowerConvexBaseline(spectrum)
    %lowerConvexBaseline - Interpolate the lower hull in feature-index space
    count = numel(spectrum);
    if count <= 2
        baseline = spectrum;
        return
    end
    vertices = zeros(1, count);
    depth = 0;
    for point = 1:count
        while depth >= 2
            first = vertices(depth - 1);
            second = vertices(depth);
            crossProduct = (second - first)*(spectrum(point) - spectrum(first)) - ...
                (spectrum(second) - spectrum(first))*(point - first);
            if crossProduct > 0
                break
            end
            depth = depth - 1;
        end
        depth = depth + 1;
        vertices(depth) = point;
    end
    vertices = vertices(1:depth);
    baseline = interp1(vertices, spectrum(vertices), 1:count, 'linear');
end
