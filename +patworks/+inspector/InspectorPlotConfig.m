classdef InspectorPlotConfig
    %InspectorPlotConfig - Set inspector figure dimensions in inches
    %   CONFIG = InspectorPlotConfig creates the source inspector defaults.
    %
    %   CONFIG = InspectorPlotConfig(ScoresFigSize=[W H],...) overrides
    %   any of the six figure sizes. Use PlotConfig=CONFIG in inspect.
    %
    %   See also PCAInspector, PLSInspector
    properties (SetAccess = private)
        ScoresFigSize = [7.0 6.2]
        LoadingsFigSize = [10.8 4.8]
        VarianceFigSize = [10.4 5.0]
        SpectraFigSize = [10.8 4.8]
        DistancesFigSize = [8.6 5.6]
        RegressionFigSize = [7.2 6.2]
    end
    methods
        function obj = InspectorPlotConfig(options)
            arguments
                options.ScoresFigSize {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = [7.0 6.2]
                options.LoadingsFigSize {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = [10.8 4.8]
                options.VarianceFigSize {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = [10.4 5.0]
                options.SpectraFigSize {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = [10.8 4.8]
                options.DistancesFigSize {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = [8.6 5.6]
                options.RegressionFigSize {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = [7.2 6.2]
            end
            names = fieldnames(options);
            for index = 1:numel(names)
                name = names{index};
                if ~isvector(options.(name)) || numel(options.(name)) ~= 2
                    error('patworks:inspector:InvalidFigureSize', ...
                        'Figure sizes must contain width and height.');
                end
                obj.(name) = reshape(double(options.(name)),1,2);
            end
        end
    end
end
