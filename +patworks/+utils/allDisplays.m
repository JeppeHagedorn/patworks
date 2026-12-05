function displays = allDisplays()
    %allDisplays - List concrete native PATworks plot constructors
    %   D = allDisplays returns a sorted N-by-2 cell array of class names
    %   and constructor handles for the ten concrete native plot classes.
    %
    %   This native discovery adapts an upstream naming quirk: Python tests
    %   the suffix "Display" and returns only the abstract Display protocol.
    %   Native discovery returns usable implementations of that protocol.
    %
    %   See also allEstimators, allFunctions, patworks.plotting.Display
    displays = patworks.utils.internal.discover('displays');
end
