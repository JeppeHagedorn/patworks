function [color, marker] = roleStyle(name, index, groups)
    %roleStyle - Colour and marker for a group; fixed for the standard roles
    %   [COLOR,MARKER] = roleStyle(NAME,INDEX,GROUPS) gives calibration/
    %   training blue circles, test orange squares and validation green
    %   triangles everywhere. Any other group takes the INDEX-th colour of a
    %   palette that never uses coral (reserved for limits):
    %     - when GROUPS contains a standard role: purple, brown, gold, teal,
    %       pink, grey (so they never look like calibration/test/validation)
    %     - otherwise: blue, orange, green, purple, brown, gold, teal, pink, grey
    %   INDEX counts non-standard groups only. GROUPS defaults to NAME.
    %   The group "(missing)" (samples without a ColorBy value) is light
    %   grey (missingColor). Component lines (loadings) use the same
    %   palette, so coral never marks a component.
    arguments
        name (1,1) string
        index (1,1) double {mustBeInteger, mustBePositive} = 1
        groups (:,1) string = name
    end
    S = patworks.plotting.Style;
    tab10 = patworks.plotting.internal.colorMap('tab10');
    key = lower(name);
    [grey, missingLabel] = patworks.plot.internal.missingColor();
    if name == missingLabel
        color = grey; marker = 'o';
    elseif any(key == ["calibration","train","training","cal"])
        color = toRgb(S.DatasetColors.train); marker = S.DatasetMarkers.train;
    elseif any(key == ["test","prediction","external"])
        color = toRgb(S.DatasetColors.test); marker = S.DatasetMarkers.test;
    elseif any(key == ["validation","val"])
        color = toRgb(S.DatasetColors.val); marker = S.DatasetMarkers.val;
    else
        if any(patworks.plot.internal.isStandardRole(groups))
            palette = [5 6 9 10 7 8];
        else
            palette = [1 2 3 5 6 9 10 7 8];
        end
        color = tab10(palette(mod(index - 1, numel(palette)) + 1), :);
        marker = S.CycleMarkers{mod(index - 1, numel(S.CycleMarkers)) + 1};
    end
end

function rgb = toRgb(hex)
    rgb = patworks.plotting.internal.colorRgb(hex);
end
