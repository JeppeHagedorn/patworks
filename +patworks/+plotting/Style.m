classdef Style
    %Style - Colors, fonts, marker and figure-size constants of the PATworks style
    %   S = patworks.plotting.Style holds the constants every PATworks figure
    %   uses: tab10 categorical colors, Helvetica fonts and sizes, cohort
    %   colors and markers (calibration, test, validation), the limit color
    %   and the default figure sizes. Lower-level constants used by the
    %   plotting classes and the inspectors; docs/VISUAL_STYLE.md is the
    %   style specification.
    %
    %   Properties (constant):
    %       DatasetColors, DatasetMarkers - per cohort (train, test, val)
    %       CycleMarkers                  - marker sequence for groups
    %       FontName, AxesFontSize, TitleFontSize, LegendFontSize, ...
    %       LineWidth, AxesLineWidth, GridAlpha, MarkerSize, MarkerAlpha
    %       ThresholdColor ("#E15759"), ReferenceColor, ZeroLineColor
    %       DefaultFigSize, SpectralFigSize, SquareFigSize - inches
    %
    %   Example:
    %       S = patworks.plotting.Style;
    %       disp(S.ThresholdColor)
    %       disp(S.DefaultFigSize)
    %
    %   See also setupFigure, BasePlot
    properties (Constant)
        DatasetColors = struct('train','#4E79A7','test','#F28E2B','val','#59A14F')
        DatasetMarkers = struct('train','o','test','s','val','^')
        CycleMarkers = {'o','s','^','d','v','p','h','>','<'}
        FontName = 'Helvetica'
        AxesFontSize = 14
        TiledAxesFontSize = 12
        TitleFontSize = 15
        TiledTitleFontSize = 13
        LegendFontSize = 11
        ColorbarFontSize = 12
        AnnotationFontSize = 10
        LineWidth = 1.5
        AxesLineWidth = 1.0
        GridAlpha = 0.15
        MarkerSize = 52
        MarkerAlpha = 0.78
        ThresholdColor = '#E15759'
        ReferenceColor = '#4D4D4D'
        ZeroLineColor = '#666666'
        DefaultFigSize = [10.4 5.2]
        SpectralFigSize = [10.8 4.8]
        SquareFigSize = [7.0 6.2]
    end
end
