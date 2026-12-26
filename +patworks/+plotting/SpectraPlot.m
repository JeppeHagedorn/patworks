classdef SpectraPlot < patworks.plotting.BasePlot
    %SpectraPlot - Draw spectra as lines, colored by label or reference value
    %   Lower-level drawing class used by the inspectors; for a standard
    %   figure use patworks.plot.spectra. OBJ = patworks.plotting.SpectraPlot(
    %   X, Y) holds the spectra in the rows of Y against the axis X;
    %   OBJ.show() draws them (default labels "Spectrum 1", ...).
    %
    %   Inputs:
    %       X - axis values (one per column of Y)
    %       Y - spectra, one per row (a vector is one spectrum)
    %
    %   Options:
    %       ColorBy       - one value or label per spectrum (continuous values
    %                       give a viridis colorbar, labels give tab10 colors)
    %       ColorMode     - "categorical" or "continuous" (default: detected)
    %       Colormap      - colormap for continuous coloring
    %       ColorbarLabel - colorbar title (default 'Reference Value')
    %       Labels        - one name per spectrum (legend and data tips; a
    %                       blank name gets no legend entry)
    %       ShowEnvelope  - draw mean +/- 1 SD behind the lines (default false)
    %       ReverseX      - reverse the x axis, e.g. for cm^-1 (default false)
    %       show/render also take Alpha (0.75), LineWidth (1.5), Color,
    %       LineStyle and the BasePlot options (Visible, Title, XLim, ...);
    %       XLim rescales the y axis unless YLim is given
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       v = patworks.plotting.SpectraPlot(d.Axis, d.X, ColorBy=d.Y(:, 1), ColorbarLabel="Extract");
    %       v.show(Visible="off", XLabel=d.axisLabel());
    %
    %   See also patworks.plot.spectra, FeatureSelectionPlot, BasePlot
    properties (SetAccess=protected)
        X
        Y
        Labels
        ColorBy
        Colormap
        ColorMode
        ColorbarLabel
        IsCategorical
        LabelsProvided
        ShowEnvelope = false
        ReverseX = false
    end
    methods
        function obj = SpectraPlot(x,y,options)
            arguments
                x {mustBeNumeric,mustBeReal,mustBeFinite,mustBeVector,mustBeNonempty}
                y {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
                options.Labels = []
                options.ColorBy = []
                options.Colormap = []
                options.ColorMode = []
                options.ColorbarLabel {mustBeTextScalar} = 'Reference Value'
                options.ShowEnvelope (1,1) logical = false
                options.ReverseX (1,1) logical = false
            end
            if ~ismatrix(y)
                error('patworks:plotting:InvalidDimensions','Y must be a spectrum or spectra matrix.');
            end
            if isvector(y)
                y = reshape(y,1,[]);
            end
            if numel(x)~=size(y,2)
                error('patworks:plotting:InvalidDimensions','X must match the spectral width.');
            end
            obj.X = double(x(:).');
            obj.Y = double(y);
            obj.LabelsProvided = ~isempty(options.Labels);
            obj.Labels = "Spectrum "+string(1:size(y,1));
            if obj.LabelsProvided
                obj.Labels = reshape(string(options.Labels),1,[]);
            end
            info = patworks.plotting.internal.coloring(options.ColorBy, ...
                size(y,1),options.ColorMode,options.Colormap);
            obj.ColorBy = options.ColorBy;
            obj.Colormap = info.Colormap;
            obj.ColorMode = options.ColorMode;
            obj.ColorbarLabel = options.ColorbarLabel;
            obj.IsCategorical = info.IsCategorical;
            obj.ShowEnvelope = options.ShowEnvelope;
            obj.ReverseX = options.ReverseX;
        end
        function data = getData(obj)
            info = patworks.plotting.internal.coloring(obj.ColorBy, ...
                size(obj.Y,1),obj.ColorMode,obj.Colormap);
            data = struct('X',obj.X,'Y',obj.Y,'Colors',info.Colors, ...
                'Labels',obj.Labels,'IsCategorical',obj.IsCategorical);
        end
    end
    methods (Access=protected)
        function labels = defaultLabels(~)
            labels = struct('XLabel','Spectral Coordinate','YLabel','Signal Intensity');
        end
        function dimensions = defaultFigureSize(~)
            dimensions = patworks.plotting.Style.SpectralFigSize;
        end
        function mode = axesMode(~)
            mode = "spectral";
        end
        function renderCore(obj,ax,options)
            % What earlier renders drew, in creation order.
            earlier = flipud(findobj(ax,'-property','DisplayName'));
            info = patworks.plotting.internal.coloring(obj.ColorBy, ...
                size(obj.Y,1),obj.ColorMode,obj.Colormap);
            defaultAlpha = 0.78;
            if size(obj.Y,1) > 40
                defaultAlpha = 0.55;
            end
            options.Alpha = patworks.plotting.internal.option(options,'Alpha',defaultAlpha);
            options.LineWidth = patworks.plotting.internal.option(options,'LineWidth', ...
                patworks.plotting.Style.LineWidth);
            if obj.ShowEnvelope && size(obj.Y,1) >= 2
                mu = mean(obj.Y,1);
                sd = std(obj.Y,0,1);
                envPatch = patch(ax,[obj.X fliplr(obj.X)], ...
                    [mu-sd fliplr(mu+sd)],patworks.plotting.internal.colorRgb(patworks.plotting.Style.DatasetColors.train), ...
                    'FaceAlpha',0.12,'EdgeColor','none','DisplayName','Mean ± 1 SD');
                envPatch.HitTest = 'off';
                envPatch.PickableParts = 'none';
            end
            usedGroups = false(numel(info.Categories),1);
            count = size(obj.Y,1);
            if isempty(obj.ColorBy)
                count = min(count,numel(obj.Labels));
            end
            batchLegendHandles = gobjects(0,1);
            useBatch = count > 16;
            if useBatch
                batchLegendHandles = obj.renderBatchLines(ax,count,info,options);
            else
                for index = 1:count
                    rowOptions = options;
                    rowOptions.Label = '';
                    specLabel = obj.Labels(min(index,numel(obj.Labels)));
                    tipRows = {'Spectrum',specLabel};
                    if isempty(obj.ColorBy)
                        if obj.LabelsProvided || size(obj.Y,1)<=10
                            rowOptions.Label = specLabel;
                        end
                    else
                        rowOptions.Color = info.Colors(index,:);
                        if info.IsCategorical
                            catName = info.Categories(info.Groups(index));
                            tipRows(end+1,:) = {'Group',catName}; %#ok<AGROW>
                            if ~usedGroups(info.Groups(index))
                                rowOptions.Label = catName;
                                usedGroups(info.Groups(index)) = true;
                            end
                        else
                            tipRows(end+1,:) = {char(string(obj.ColorbarLabel)), ...
                                obj.ColorBy(index)}; %#ok<AGROW>
                        end
                    end
                    rowOptions.DataTipRows = tipRows;
                    rowOptions.XTipLabel = 'Coordinate';
                    rowOptions.YTipLabel = 'Intensity';
                    patworks.plotting.internal.lineData(ax,obj.X,obj.Y(index,:),rowOptions);
                end
            end
            if obj.ReverseX
                ax.XDir = 'reverse';
            end
            if isfield(options,'XLim') && ~isempty(options.XLim) && ...
                    (~isfield(options,'YLim') || isempty(options.YLim))
                ylim(ax,patworks.plotting.calculateYLimForXLim(obj.X,obj.Y,options.XLim));
            end
            isContinuous = ~isempty(obj.ColorBy) && ~info.IsCategorical;
            if isContinuous
                patworks.plotting.internal.addColorbar(ax,info,obj.ColorbarLabel);
            end
            if useBatch
                % The legend lists the named objects of the axes. An existing
                % legend has added the unnamed lines of this stack as
                % "data1", ...: naming the entries drops those too. A stack
                % colored by value names none and adds no legend of its own.
                entries = [namedEntries(earlier); batchLegendHandles(:)];
                if ~isempty(batchLegendHandles) || (~isempty(entries) && hasLegend(ax))
                    lgd = legend(ax,entries,'Location','best');
                    patworks.plotting.internal.enableInteractiveLegend(lgd);
                end
            elseif isContinuous
                % The colorbar explains a small stack. Its lines have no
                % legend icon, so an existing legend stays as it is.
                return
            elseif isempty(unnamedTraces(ax))
                patworks.plotting.internal.updateLegend(ax);
            else
                % legend(ax,'show') would list the unnamed lines of the large
                % stack an earlier render drew into these axes.
                entries = namedEntries(flipud(findobj(ax,'-property','DisplayName')));
                if ~isempty(entries)
                    lgd = legend(ax,entries);
                    patworks.plotting.internal.enableInteractiveLegend(lgd);
                end
            end
        end
    end
    methods (Access=private)
        function legendHandles = renderBatchLines(obj,ax,count,info,options)
            S = patworks.plotting.Style;
            getOpt = @(name,fb) patworks.plotting.internal.option(options,name,fb);
            lw = getOpt('LineWidth',S.LineWidth);
            ls = getOpt('LineStyle','-');
            mk = getOpt('Marker','none');
            ms = getOpt('MarkerSize',6);
            alpha = double(getOpt('Alpha',0.55));
            fixedColor = patworks.plotting.internal.colorRgb(getOpt('Color',[]));

            hLines = plot(ax,obj.X(:),obj.Y(1:count,:).', ...
                'LineWidth',lw,'LineStyle',ls,'Marker',mk,'MarkerSize',ms);

            palette = ax.ColorOrder;
            nPal = size(palette,1);
            startIdx = ax.ColorOrderIndex;
            colorCell = cell(count,1);
            nameCell = cell(count,1);
            tipCell = cell(count,1);
            showInLegend = false(count,1);
            usedGroups = false(numel(info.Categories),1);

            for i = 1:count
                specLabel = char(obj.Labels(min(i,numel(obj.Labels))));
                dispName = '';
                group = "";
                value = NaN;
                if ~isempty(fixedColor)
                    rgb = fixedColor;
                elseif isempty(obj.ColorBy)
                    palIdx = mod(startIdx + i - 2, nPal) + 1;
                    rgb = palette(palIdx,:);
                else
                    rgb = info.Colors(i,:);
                end
                if isempty(obj.ColorBy)
                    if obj.LabelsProvided && ~isempty(specLabel)
                        dispName = specLabel;
                        showInLegend(i) = true;
                    end
                elseif info.IsCategorical
                    g = info.Groups(i);
                    group = string(info.Categories(g));
                    if ~usedGroups(g)
                        dispName = char(info.Categories(g));
                        usedGroups(g) = true;
                        showInLegend(i) = true;
                    end
                else
                    value = double(obj.ColorBy(i));
                end
                if ~isnumeric(rgb) || numel(rgb) ~= 3
                    colorCell{i} = rgb;   % text such as 'k', for MATLAB to read
                elseif alpha < 1
                    colorCell{i} = [reshape(double(rgb),1,3), alpha];
                else
                    colorCell{i} = reshape(double(rgb),1,3);
                end
                nameCell{i} = dispName;
                % Each line carries its own tip, so several stacks in one
                % axes keep theirs.
                tipCell{i} = struct('Label',string(specLabel),'Group',group, ...
                    'Value',value,'ValueLabel',string(obj.ColorbarLabel));
            end
            if isempty(fixedColor) && isempty(obj.ColorBy)
                ax.ColorOrderIndex = mod(startIdx + count - 1, nPal) + 1;
            end
            set(hLines,{'Color'},colorCell,{'DisplayName'},nameCell,{'UserData'},tipCell);
            legendHandles = hLines(showInLegend);
            setappdata(ax,'PATworksUnnamedTraces',[unnamedTraces(ax); hLines(~showInLegend)]);
            fig = ancestor(ax,'figure');
            if ~isempty(fig) && isvalid(fig)
                dcm = datacursormode(fig);
                dcm.UpdateFcn = @spectraBatchTipCallback;
            end
        end
    end
end

function txt = spectraBatchTipCallback(~,eventObj)
    pos = eventObj.Position;
    data = eventObj.Target.UserData;
    txt = {sprintf('Coordinate: %.4g',pos(1)), sprintf('Intensity: %.4g',pos(2))};
    if isstruct(data) && isscalar(data) && ...
            all(isfield(data,{'Label','Group','Value','ValueLabel'}))
        txt = [{sprintf('Spectrum: %s',data.Label)}, txt];
        if strlength(data.Group) > 0
            txt{end+1} = sprintf('Group: %s',data.Group);
        elseif ~isnan(data.Value)
            txt{end+1} = sprintf('%s: %.4g',data.ValueLabel,data.Value);
        end
    end
end

function entries = namedEntries(objects)
    % The objects legend(ax,'show') would name: a DisplayName, a visible
    % handle and a legend icon, as in updateLegend.
    entries = gobjects(0,1);
    if isempty(objects)
        return
    end
    named = objects(strlength(string(get(objects,{'DisplayName'}))) > 0);
    for k = 1:numel(named)
        item = named(k);
        if string(item.HandleVisibility) == "off"
            continue
        end
        iconOn = true;
        try %#ok<TRYNC>
            iconOn = string(item.Annotation.LegendInformation.IconDisplayStyle) ~= "off";
        end
        if iconOn
            entries(end+1,1) = item; %#ok<AGROW>
        end
    end
end

function traces = unnamedTraces(ax)
    % Unnamed lines of large stacks that legend(ax,'show') would list as
    % "data1", "data2", ...
    traces = gobjects(0,1);
    if ~isappdata(ax,'PATworksUnnamedTraces')
        return
    end
    traces = getappdata(ax,'PATworksUnnamedTraces');
    traces = traces(isvalid(traces));
    if ~isempty(traces)
        traces = traces(string(get(traces,{'HandleVisibility'})) ~= "off");
    end
end

function tf = hasLegend(ax)
    tf = ~isempty(ax.Legend) && isvalid(ax.Legend);
end
