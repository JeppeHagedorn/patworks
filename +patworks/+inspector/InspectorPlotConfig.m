classdef InspectorPlotConfig
    %InspectorPlotConfig - Figure sizes for the figures opened by inspect
    %   CONFIG = patworks.inspector.InspectorPlotConfig() holds the default
    %   width and height, in inches, of each figure that PCAInspector and
    %   PLSInspector open in inspect. Pass PlotConfig=CONFIG to inspect to
    %   change them, e.g. for a smaller screen or exported figures.
    %
    %   Options (each [width height] in inches):
    %       ScoresFigSize     - score plots ([7.0 6.2])
    %       LoadingsFigSize   - loadings ([10.8 4.8])
    %       VarianceFigSize   - explained variance ([10.4 5.0])
    %       SpectraFigSize    - raw and preprocessed spectra ([10.8 4.8])
    %       DistancesFigSize  - Q and T² distances ([8.6 5.6])
    %       RegressionFigSize - predicted vs measured, residuals ([7.2 6.2])
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       model = fit(patworks.decomposition.PCA(NumComponents=2), cal);
    %       inspector = patworks.inspector.PCAInspector(model, cal.X);
    %       config = patworks.inspector.InspectorPlotConfig(ScoresFigSize=[5 4], LoadingsFigSize=[8 3]);
    %       figures = inspect(inspector, PlotConfig=config, Visible="off");
    %       closeFigures(inspector);
    %
    %   See also patworks.inspector.PCAInspector, patworks.inspector.PLSInspector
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
