classdef SpectraPlot < patworks.plotting.BasePlot
    %SpectraPlot - Display spectra with sample labels, envelopes, or reference colors
    %   OBJ = SpectraPlot(X,Y) plots spectra in the rows of Y against X
    %   using wide landscape proportions and tight horizontal framing.
    %   A vector Y represents one spectrum. Default labels are Spectrum 1,
    %   Spectrum 2, ..., Spectrum N (one-based MATLAB indexing).
    %
    %   OBJ = SpectraPlot(...,Labels=L,ColorBy=C,Colormap=MAP) supports
    %   explicit labels and Viridis continuous or tab10 categorical colors.
    %   ColorMode="categorical" or "continuous" overrides detection.
    %   ShowEnvelope=true draws the sample mean and +/-1 SD band behind the
    %   traces. ReverseX=true reverses the horizontal axis (e.g., cm^-1).
    %
    %   SHOW and render accept Alpha=0.75 and LineWidth=1.5, plus native
    %   Color and LineStyle overrides. XLim automatically rescales YLim
    %   from the visible data unless YLim is explicitly supplied.
    %
    %   See also FeatureSelectionPlot, ScoresPlot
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
            batchLegendHandles = [];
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
            if ~isempty(obj.ColorBy) && ~info.IsCategorical
                patworks.plotting.internal.addColorbar(ax,info,obj.ColorbarLabel);
            elseif useBatch
                if ~isempty(batchLegendHandles)
                    lgd = legend(ax,batchLegendHandles,'Location','best');
                    patworks.plotting.internal.enableInteractiveLegend(lgd);
                end
            else
                patworks.plotting.internal.updateLegend(ax);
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
            showInLegend = false(count,1);
            usedGroups = false(numel(info.Categories),1);

            for i = 1:count
                specLabel = char(obj.Labels(min(i,numel(obj.Labels))));
                dispName = '';
                if ~isempty(fixedColor)
                    rgb = fixedColor;
                elseif isempty(obj.ColorBy)
                    palIdx = mod(startIdx + i - 2, nPal) + 1;
                    rgb = palette(palIdx,:);
                else
                    rgb = info.Colors(i,:);
                end
                if isempty(obj.ColorBy)
                    if obj.LabelsProvided
                        dispName = specLabel;
                        showInLegend(i) = true;
                    end
                elseif info.IsCategorical
                    g = info.Groups(i);
                    if ~usedGroups(g)
                        dispName = char(info.Categories(g));
                        usedGroups(g) = true;
                        showInLegend(i) = true;
                    end
                end
                if alpha < 1
                    colorCell{i} = [reshape(double(rgb),1,3), alpha];
                else
                    colorCell{i} = reshape(double(rgb),1,3);
                end
                nameCell{i} = dispName;
            end
            if isempty(fixedColor) && isempty(obj.ColorBy)
                ax.ColorOrderIndex = mod(startIdx + count - 1, nPal) + 1;
            end
            idxCell = num2cell((1:count).');
            set(hLines,{'Color'},colorCell,{'DisplayName'},nameCell,{'UserData'},idxCell);
            legendHandles = hLines(showInLegend);
            fig = ancestor(ax,'figure');
            if ~isempty(fig) && isvalid(fig)
                meta = struct('Lines',{hLines},'Labels',{obj.Labels},'ColorBy',{obj.ColorBy}, ...
                    'ColorbarLabel',string(obj.ColorbarLabel),'IsCategorical',info.IsCategorical, ...
                    'Categories',{info.Categories},'Groups',{info.Groups});
                ax.UserData = meta;
                dcm = datacursormode(fig);
                dcm.UpdateFcn = @spectraBatchTipCallback;
            end
        end
    end
end

function txt = spectraBatchTipCallback(~,eventObj)
    pos = eventObj.Position;
    target = eventObj.Target;
    txt = {sprintf('Coordinate: %.4g',pos(1)), sprintf('Intensity: %.4g',pos(2))};
    ax = ancestor(target,'axes');
    if ~isempty(ax) && isstruct(ax.UserData) && isfield(ax.UserData,'Labels') && ...
            isnumeric(target.UserData) && isscalar(target.UserData)
        meta = ax.UserData;
        idx = target.UserData;
        specLabel = char(meta.Labels(min(idx,numel(meta.Labels))));
        txt = [{sprintf('Spectrum: %s',specLabel)}, txt];
        if ~isempty(meta.ColorBy)
            if meta.IsCategorical
                txt{end+1} = sprintf('Group: %s',char(meta.Categories(meta.Groups(idx))));
            else
                txt{end+1} = sprintf('%s: %.4g',char(meta.ColorbarLabel),meta.ColorBy(idx));
            end
        end
    end
end
