function displays = allDisplays()
    %allDisplays - List the plot classes that correspond to chemotools displays
    %   D = patworks.utils.allDisplays() returns an N-by-2 cell array, sorted by
    %   name: the class name and a handle to its constructor for each concrete
    %   patworks.plotting plot class (DistancesPlot, ScoresPlot, ...). Use it
    %   to check what has a chemotools counterpart; for new figures use the
    %   patworks.plot functions instead.
    %
    %   Notes:
    %       chemotools itself lists only its abstract Display protocol; the
    %       classes returned here are the usable implementations.
    %
    %   Example:
    %       displays = patworks.utils.allDisplays();
    %       displays(:, 1)
    %
    %   See also allEstimators, allFunctions, patworks.plot.spectra
    displays = patworks.utils.internal.discover('displays');
end
