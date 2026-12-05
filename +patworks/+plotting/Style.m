classdef Style
    %Style - Visual theme, typography, and palette constants for PATworks
    %   Style centralizes the PATworks visual grammar: tab10 categorical
    %   colors, Viridis continuous colormaps, Helvetica typography, wide
    %   landscape proportions for spectral views, and distinct cohort
    %   markers for calibration, test, and validation splits.
    %
    %   See also BasePlot, setupFigure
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
