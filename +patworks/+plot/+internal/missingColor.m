function [color, label] = missingColor()
    %missingColor - Neutral grey and legend label for samples without a ColorBy value
    %   [COLOR,LABEL] = missingColor() returns the light grey used for
    %   samples whose ColorBy value is missing (NaN, <missing>, <undefined>
    %   or empty text) in every plot, and the group name "(missing)". The
    %   grey is lighter than the tab10 grey of ordinary groups, so it never
    %   reads as a group or as the lowest value of a continuous scale.
    color = [0.72 0.72 0.72];
    label = "(missing)";
end
