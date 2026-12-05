function [color, marker] = roleStyle(name, index)
    %roleStyle - Colour and marker for a group, fixed for the standard roles
    %   Calibration/training is blue circles, test orange squares and
    %   validation green triangles everywhere; other groups take the next
    %   tab10 colours (from the fourth) and cycle markers. INDEX is the
    %   group's position among non-standard groups.
    S = patworks.plotting.Style;
    tab10 = patworks.plotting.internal.colorMap('tab10');
    key = lower(string(name));
    if any(key == ["calibration","train","training","cal"])
        color = hexColor(S.DatasetColors.train); marker = S.DatasetMarkers.train;
    elseif any(key == ["test","prediction","external"])
        color = hexColor(S.DatasetColors.test); marker = S.DatasetMarkers.test;
    elseif any(key == ["validation","val"])
        color = hexColor(S.DatasetColors.val); marker = S.DatasetMarkers.val;
    else
        color = tab10(mod(index - 1 + 3, 10) + 1, :);
        marker = S.CycleMarkers{mod(index - 1, numel(S.CycleMarkers)) + 1};
    end
end

function rgb = hexColor(hex)
    rgb = patworks.plotting.internal.colorRgb(hex);
end
