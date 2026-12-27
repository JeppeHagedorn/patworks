classdef PredictedVsActualPlot < patworks.plotting.BasePlot
    %PredictedVsActualPlot - Draw predicted against reference values with a metrics box
    %   Lower-level drawing class used by the inspectors; for a standard
    %   figure use patworks.plot.predicted. OBJ = patworks.plotting.
    %   PredictedVsActualPlot(Y, YHAT) holds reference and predicted values
    %   (same size) and OBJ.show() draws them with the 1:1 line and a box
    %   with n, RMSE (named RMSEC/RMSEP from Label), R², bias, SEP, Syx and
    %   slope.
    %
    %   Options:
    %       Response      - response column when Y is a matrix (default 1)
    %       Label         - cohort name, e.g. "Calibration" or "Test"
    %       ShowMetrics   - draw the metrics box (default true)
    %       NumComponents - number of LVs, shown in the box header
    %       CVRMSE        - RMSECV, shown in the box header
    %       Units         - response units, added to the axis labels and to
    %                       the RMSE in the box
    %       ColorBy, ColorMode, Colormap, ColorbarLabel ("Value") - coloring
    %       SampleIDs     - names shown in data tips
    %       Color ("#4E79A7"), Marker, AddIdealLine (true) - display (default
    %                       marker "o"; from the eleventh category on the
    %                       default markers differ, see Style.CycleMarkers)
    %
    %   Properties:
    %       YTrue, YPred, Response and the options above
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration"); test = d.role("test");
    %       model = fit(patworks.regression.PLS(NumComponents=4), cal.X, cal.Y);
    %       v = patworks.plotting.PredictedVsActualPlot(test.Y, predict(model, test.X), Label="Test", NumComponents=4);
    %       v.show(Visible="off");
    %
    %   See also patworks.plot.predicted, YResidualsPlot, QQPlot
    properties (SetAccess=private)
        YTrue
        YPred
        Response = 1
        ColorBy = []
        SampleIDs = []
        Label = ""
        Color = "#4E79A7"
        Colormap = []
        Marker = "o"
        AddIdealLine = true
        ShowMetrics = true
        NumComponents = []
        CVRMSE = []
        Units = ""
        ColorMode = []
        ColorbarLabel = "Value"
    end
    properties (Access=private)
        Actual
        Predicted
        Multivariate = false
        MarkerGiven = false
    end
    methods
        function obj = PredictedVsActualPlot(actual,predicted,options)
            arguments
                actual {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
                predicted {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
                options.Response (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger} = 1
                options.ColorBy = []
                options.SampleIDs = []
                options.Label {mustBeTextScalar} = ""
                options.Color = "#4E79A7"
                options.Colormap = []
                options.Marker {mustBeTextScalar} = ""
                options.AddIdealLine (1,1) {mustBeA(options.AddIdealLine,'logical')} = true
                options.ShowMetrics (1,1) logical = true
                options.NumComponents = []
                options.CVRMSE = []
                options.Units {mustBeTextScalar} = ""
                options.ColorMode = []
                options.ColorbarLabel {mustBeTextScalar} = "Value"
            end
            if ~isequal(size(actual),size(predicted))
                error('patworks:plotting:ShapeMismatch','Observed and predicted arrays must have the same shape.');
            end
            [obj.Actual,obj.Multivariate] = patworks.plotting.internal.diagnosticTarget(actual,options.Response);
            obj.Predicted = patworks.plotting.internal.diagnosticTarget(predicted,options.Response);
            obj.YTrue = actual;
            obj.YPred = predicted;
            obj.MarkerGiven = strlength(string(options.Marker)) > 0;
            if ~obj.MarkerGiven
                options.Marker = "o";
            end
            names = fieldnames(options);
            for k=1:numel(names)
                obj.(names{k}) = options.(names{k});
            end
            patworks.plotting.internal.coloring( ...
                obj.ColorBy,numel(obj.Actual),obj.ColorMode,obj.Colormap);
        end
        function data = getData(obj)
            limits = [min([obj.Actual;obj.Predicted]);max([obj.Actual;obj.Predicted])];
            pm = patworks.regression.internal.predictionMetrics(obj.Actual,obj.Predicted);
            data = struct('X',obj.Actual,'Y',obj.Predicted, ...
                'IdealX',limits,'IdealY',limits, ...
                'RMSE',pm.RMSE,'RPD',pm.RPD,'ReferenceSD',pm.ReferenceSD, ...
                'R2',pm.R2,'Bias',pm.Bias, ...
                'SEP',pm.SEP,'Syx',pm.Syx,'Slope',pm.Slope,'Intercept',pm.Intercept, ...
                'NumSamples',pm.NumSamples);
        end
    end
    methods (Access=protected)
        function dimensions = defaultFigureSize(~)
            dimensions = patworks.plotting.Style.SquareFigSize;
        end
        function mode = axesMode(~)
            mode = "scatter";
        end
        function labels = defaultLabels(obj)
            text = "Predicted vs Actual";
            if obj.Multivariate
                shownTarget = obj.Response;
                if shownTarget < 0   % counted from the last response
                    shownTarget = size(obj.YTrue,2)+shownTarget+1;
                end
                text = text+" (Target "+string(shownTarget)+")";
            end
            unitSuffix = "";
            if strlength(string(obj.Units))>0
                unitSuffix = " ("+string(obj.Units)+")";
            end
            labels = struct('Title',text,'XLabel',"Reference"+unitSuffix,'YLabel',"Predicted"+unitSuffix);
        end
        function renderCore(obj,ax,options)
            S = patworks.plotting.Style;
            data = obj.getData();
            hadLegend = ~isempty(ax.Legend) && isgraphics(ax.Legend);
            if obj.AddIdealLine
                existingIdeal = findobj(ax,'Tag','PATworksIdealLine');
                delete(existingIdeal(isgraphics(existingIdeal)));
                allScatters = findobj(ax,'Type','scatter');
                allPts = [data.X(:); data.Y(:)];
                for sIdx = 1:numel(allScatters)
                    allPts = [allPts; allScatters(sIdx).XData(:); allScatters(sIdx).YData(:)]; %#ok<AGROW>
                end
                allPts = allPts(isfinite(allPts));
                span = [min(allPts) max(allPts)];
                pad = 0.03*max(diff(span),eps);
                idealLine = patworks.plotting.internal.lineData(ax, ...
                    [span(1)-pad span(2)+pad],[span(1)-pad span(2)+pad], ...
                    struct('Color',S.ReferenceColor,'LineStyle','--','Alpha',0.65, ...
                    'LineWidth',1.4,'Label','1:1 Ideal'));
                idealLine.Tag = 'PATworksIdealLine';
            end
            settings = options;
            fields = {'ColorBy','ColorMode','Colormap','ColorbarLabel','Color','Label'};
            for k=1:numel(fields)
                if ~isfield(settings,fields{k})
                    settings.(fields{k}) = obj.(fields{k});
                end
            end
            if obj.MarkerGiven && ~isfield(settings,'Marker')
                settings.Marker = obj.Marker;
            end
            settings.SampleIDs = obj.SampleIDs;
            settings.XTipLabel = 'Reference';
            settings.YTipLabel = 'Predicted';
            if isfinite(data.Slope) && isfinite(data.Intercept)
                fitResidual = obj.Predicted - (data.Intercept + data.Slope * obj.Actual);
                settings.DataTipRows = {'Error (Pred - Ref)',obj.Predicted - obj.Actual; ...
                    'Fit Residual (Syx)',fitResidual};
            else
                settings.DataTipRows = {'Error (Pred - Ref)',obj.Predicted - obj.Actual};
            end
            settings.Alpha = patworks.plotting.internal.option(options,'Alpha',S.MarkerAlpha);
            settings.SizeData = patworks.plotting.internal.option(options,'SizeData',S.MarkerSize);
            settings.EdgeColor = patworks.plotting.internal.option(options,'EdgeColor','white');
            patworks.plotting.internal.scatterData(ax,data.X,data.Y,settings);
            coloring = patworks.plotting.internal.coloring( ...
                obj.ColorBy,numel(obj.Actual),obj.ColorMode,obj.Colormap);
            if ~hadLegend && ~coloring.IsCategorical && strlength(string(settings.Label)) == 0
                legend(ax,'off');
            end
            showMetrics = patworks.plotting.internal.option(options,'ShowMetrics',obj.ShowMetrics);
            if showMetrics
                summaryLines = formatCohortMetrics(data,string(settings.Label), ...
                    obj.NumComponents,obj.CVRMSE,string(obj.Units));
                % A card of several cohorts is wide: without a box it does
                % not hide the samples behind it.
                patworks.plotting.internal.metricsBox(ax,summaryLines, ...
                    Location="southeast",Append=true, ...
                    Transparent=numCohorts(ax,summaryLines) > 1);
            end
        end
    end
end

function count = numCohorts(ax,lines)
    % Cohorts on the card once LINES are appended: each has one "(n=" line.
    card = findall(ax,'Type','text','Tag','PATworksMetricsBox');
    if ~isempty(card)
        lines = union(lines,splitlines(join(string(card(1).String),newline)));
    end
    count = nnz(contains(lines,"(n="));
end

function lines = formatCohortMetrics(data,cohortLabel,nComp,cvRmse,units)
    lines = strings(0,1);
    headerParts = strings(0,1);
    if ~isempty(nComp) && isscalar(nComp) && isfinite(nComp)
        headerParts(end+1) = sprintf('#LVs = %d',round(double(nComp)));
    end
    unitText = "";
    if strlength(units)>0
        unitText = " " + units;
    end
    if ~isempty(cvRmse) && isscalar(cvRmse) && isfinite(cvRmse)
        headerParts(end+1) = sprintf('RMSECV = %.3g%s',double(cvRmse),unitText);
    end
    if ~isempty(headerParts)
        lines(end+1,1) = strjoin(headerParts," | ");
    end
    lowerLbl = lower(strtrim(cohortLabel));
    rmseName = "RMSE";
    prefix = "";
    if strlength(cohortLabel)>0
        if lowerLbl=="cv" || contains(lowerLbl,["cross-validation","cross validation","(cv)"])
            rmseName = "RMSECV";
            prefix = cohortLabel + " ";
        elseif any(contains(lowerLbl,["train","cal"]))
            rmseName = "RMSEC";
            prefix = cohortLabel + " ";
        elseif any(contains(lowerLbl,["test","hold","ext","pred"]))
            rmseName = "RMSEP";
            prefix = cohortLabel + " ";
        elseif contains(lowerLbl,"val")
            rmseName = "RMSEV";
            prefix = cohortLabel + " ";
        else
            prefix = cohortLabel + " ";
        end
    end
    % The bias of a calibration set is zero up to round-off.
    biasText = "0";
    if ~(abs(data.Bias) <= 1e-10*data.RMSE)
        biasText = sprintf("%+.2g",data.Bias);
    end
    if isfinite(data.R2)
        lines(end+1,1) = sprintf('%s(n=%d): %s = %.3g%s | R² = %.3f | Bias = %s', ...
            prefix,data.NumSamples,rmseName,data.RMSE,unitText,data.R2,biasText);
    else
        lines(end+1,1) = sprintf('%s(n=%d): %s = %.3g%s | Bias = %s', ...
            prefix,data.NumSamples,rmseName,data.RMSE,unitText,biasText);
    end
    % The other errors share the unit of the RMSE: writing it once keeps the
    % card inside a narrow figure.
    detailParts = strings(0,1);
    if ~isnan(data.RPD)
        % Inf (an exact fit) is shown; NaN (no spread to divide) is not.
        detailParts(end+1) = sprintf('%s = %.3g',replace(rmseName,"RMSE","RPD"),data.RPD);
    end
    if isfinite(data.SEP)
        detailParts(end+1) = sprintf('SEP = %.3g',data.SEP);
    end
    if isfinite(data.Syx)
        detailParts(end+1) = sprintf('Syx = %.3g',data.Syx);
    end
    if isfinite(data.Slope)
        detailParts(end+1) = sprintf('Slope = %.3f',data.Slope);
    end
    if ~isempty(detailParts)
        lines(end+1,1) = strjoin(detailParts," | ");
    end
    lines = strtrim(lines);
end
