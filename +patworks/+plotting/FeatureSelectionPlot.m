classdef FeatureSelectionPlot < patworks.plotting.SpectraPlot
    %FeatureSelectionPlot - Draw spectra with the excluded variable regions shaded
    %   Lower-level drawing class used by the inspectors; for a standard
    %   figure use patworks.plot.regions. OBJ = patworks.plotting.
    %   FeatureSelectionPlot(X, Y, SUPPORT) draws the spectra Y against the
    %   axis X like SpectraPlot and shades every run of variables where the
    %   logical mask SUPPORT is false (the excluded regions). Shading follows
    %   the exact axis values, also on descending axes.
    %
    %   Inputs:
    %       X       - axis values
    %       Y       - spectra, one per row
    %       SUPPORT - true for kept variables, one per column of Y
    %
    %   Options:
    %       SelectionColor - shading color (default '#E15759')
    %       SelectionAlpha - shading transparency (default 0.2)
    %       Labels, ColorBy, Colormap, ColorMode, ColorbarLabel - as in
    %                        SpectraPlot
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       keep = d.Axis > 1150 & d.Axis < 1300;
    %       v = patworks.plotting.FeatureSelectionPlot(d.Axis, d.X(1:5, :), keep);
    %       v.show(Visible="off");
    %
    %   See also patworks.plot.regions, SpectraPlot, patworks.featureSelection.VIPSelector
    properties (SetAccess=private)
        Support
        SelectionColor
        SelectionAlpha
    end
    methods
        function obj = FeatureSelectionPlot(x,y,support,options)
            arguments
                x
                y
                support {mustBeVector,mustBeNonempty}
                options.SelectionColor = '#E15759'
                options.SelectionAlpha (1,1) {mustBeNumeric,mustBeReal,mustBeNonnegative} = 0.2
                options.Labels = []
                options.ColorBy = []
                options.Colormap = []
                options.ColorMode = []
                options.ColorbarLabel {mustBeTextScalar} = 'Reference Value'
            end
            args = rmfield(options,{'SelectionColor','SelectionAlpha'});
            args = namedargs2cell(args);
            obj@patworks.plotting.SpectraPlot(x,y,args{:});
            if numel(support)~=numel(obj.X)
                error('patworks:plotting:InvalidDimensions','Support must match X.');
            end
            obj.Support = reshape(logical(support),1,[]);
            obj.SelectionColor = options.SelectionColor;
            obj.SelectionAlpha = options.SelectionAlpha;
        end
        function data = getData(obj)
            data = getData@patworks.plotting.SpectraPlot(obj);
            data.Support = obj.Support;
            data.ExcludedRegions = obj.excludedRegions();
        end
    end
    methods (Access=protected)
        function renderCore(obj,ax,options)
            renderCore@patworks.plotting.SpectraPlot(obj,ax,options);
            legendHandles = gobjects(0,1);
            children = flipud(ax.Children(:));
            for index = 1:numel(children)
                child = children(index);
                if isprop(child,'DisplayName') && ...
                        strlength(string(child.DisplayName))>0 && ...
                        string(child.HandleVisibility)~="off"
                    iconOn = true;
                    try %#ok<TRYNC>
                        iconOn = string(child.Annotation.LegendInformation.IconDisplayStyle)~="off";
                    end
                    if iconOn
                        legendHandles(end+1,1) = child; %#ok<AGROW>
                    end
                end
            end
            regions = obj.excludedRegions();
            rgb = patworks.plotting.internal.colorRgb(obj.SelectionColor);
            labeledRegion = false;
            for index = 1:size(regions,1)
                label = '';
                if ~labeledRegion
                    label = 'Excluded Features';
                end
                if regions(index,1) == regions(index,2)
                    handle = xline(ax,regions(index,1),'-', ...
                        'Color',[rgb obj.SelectionAlpha+0.25], ...
                        'LineWidth',2.0,'DisplayName',label);
                else
                    handle = xregion(ax,regions(index,1),regions(index,2), ...
                        'FaceColor',rgb,'FaceAlpha',obj.SelectionAlpha, ...
                        'EdgeColor','none','DisplayName',label);
                end
                if labeledRegion
                    handle.HandleVisibility = 'off';
                else
                    legendHandles(end+1,1) = handle; %#ok<AGROW>
                    labeledRegion = true;
                end
            end
            if ~isempty(legendHandles)
                patworks.plotting.internal.enableInteractiveLegend(ax,legendHandles);
            end
        end
    end
    methods (Access=private)
        function regions = excludedRegions(obj)
            changes = diff(double([false ~obj.Support false]));
            starts = find(changes==1);
            ends = find(changes==-1)-1;
            regions = sort([obj.X(starts).' obj.X(ends).'],2);
        end
    end
end
