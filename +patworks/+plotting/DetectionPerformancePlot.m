classdef DetectionPerformancePlot < handle
    %DetectionPerformancePlot - ROC and precision-recall curves linked to the spectra
    %   Lower-level interactive view used by the inspectors; patworks.plot
    %   has no detection-performance view. V = patworks.plotting.
    %   DetectionPerformancePlot(R, X) pairs a patworks.metrics.
    %   detectionPerformance result R with one spectrum per row (X) and
    %   V.show() draws the ROC and precision-recall curves per cohort, the
    %   operating points, the row decisions and the selected spectra. Click a
    %   decision to see its spectrum; Shift-click adds or removes.
    %
    %   Options:
    %       Axis        - axis of the spectra (default variable index)
    %       Unit        - "row" (default) or "specimen" curves; rows stay
    %                     selectable either way
    %       show takes Visible ("on" or "off")
    %
    %   Notes:
    %       Wavelengths= is a deprecated alias of Axis= (warns once per session).
    %
    %   Methods:
    %       selectSamples(V, COHORT, ROWS), exportSelected, closeFigures;
    %       V can join a SelectionLink with views of the same cohorts
    %
    %   Example:
    %       truth = [false(20, 1); true(20, 1)];
    %       scores = [linspace(0, 1, 20)'; linspace(0.6, 1.6, 20)'];
    %       cohort = repmat(["calibration"; "test"], 20, 1);
    %       r = patworks.metrics.detectionPerformance(truth, scores, Cohort=cohort);
    %       X = scores*sin(linspace(0, pi, 50));
    %       v = patworks.plotting.DetectionPerformancePlot(r, X);
    %       v.show(Visible="off");
    %       v.closeFigures();
    %
    %   See also patworks.metrics.detectionPerformance, linkSelections
    properties (SetAccess=private)
        Figure = gobjects(0)
        Axes = gobjects(0)
        Selection = struct('Cohort',{},'OriginalRow',{},'InputRow',{})
        Unit
    end
    properties (Access=private)
        Report
        Spectra
        AxisValues
        AxisLabel
        Highlight = gobjects(0)
    end
    events
        SelectionChanged
    end
    methods
        function obj = DetectionPerformancePlot(report,X,options)
            arguments
                report (1,1) struct
                X
                options.Axis = []
                options.Wavelengths   % deprecated alias of Axis
                options.Unit (1,1) string {mustBeMember(options.Unit,["row","specimen"])} = "row"
            end
            options = patworks.internal.deprecatedOption(options, "Wavelengths", "Axis", "patworks.plotting.DetectionPerformancePlot", []);
            if ~all(isfield(report,{'Rows','Summary','Curves','Threshold'})) || ...
                    ~all(ismember({'Cohort','OriginalRow','Outcome'},report.Rows.Properties.VariableNames))
                error('patworks:plotting:DetectionReport','Supply a detectionPerformance result.');
            end
            if ~any(report.Summary.Unit==options.Unit)
                error('patworks:plotting:DetectionReport','This result does not contain the requested unit.');
            end
            obj.Spectra = patworks.internal.matrix(X);
            if size(X,1)~=height(report.Rows)
                error('patworks:plotting:DetectionAlignment','Supply one aligned spectrum per report row.');
            end
            obj.AxisValues = 1:size(X,2);
            obj.AxisLabel = "Spectral variable";
            if ~isempty(options.Axis)
                validateattributes(options.Axis,{'numeric'},{'vector','real','finite','numel',size(X,2)});
                obj.AxisValues = reshape(double(options.Axis),1,[]);
                obj.AxisLabel = "Wavelength";
            end
            obj.Report = report;
            obj.Unit = options.Unit;
        end

        function [fig,ax] = show(obj,options)
            %show - Draw curves, model decisions and linked spectra
            arguments
                obj
                options.Visible {patworks.internal.mustBeOnOff} = "on"
            end
            options.Visible = patworks.internal.onOff(options.Visible);
            S = patworks.plotting.Style;
            palette = patworks.plotting.internal.colorMap('tab10');
            obj.closeFigures();
            fig = figure('Name','Detection performance','NumberTitle','off', ...
                'Visible',options.Visible,'Color','white', ...
                'DefaultAxesColorOrder',palette, ...
                'Colormap',patworks.plotting.internal.colorMap('viridis'));
            patworks.plotting.internal.lightFigure(fig);
            fig.Position(3:4) = [1040 700];
            obj.Figure = fig;
            layout = tiledlayout(fig,2,2,'Padding','compact','TileSpacing','compact');
            title(layout,sprintf('Detection performance at fixed threshold %g',obj.Report.Threshold), ...
                'FontName',S.FontName,'FontSize',S.TitleFontSize,'FontWeight','bold','Interpreter','none');
            ax = gobjects(1,4);
            modes = ["scatter","scatter","scatter","spectral"];
            for i = 1:4
                ax(i) = nexttile(layout);
                patworks.plotting.internal.styleAxes(ax(i),Mode=modes(i),Compact=true);
                hold(ax(i),'on');
            end
            obj.Axes = ax;
            names = unique(obj.Report.Rows.Cohort,'stable');
            labels = ["TN","FP","FN","TP","no-call"];
            for g = 1:numel(names)
                name = names(g);
                color = palette(mod(g-1, size(palette,1))+1,:);
                curve = obj.Report.Curves([obj.Report.Curves.Cohort]==name & [obj.Report.Curves.Unit]==obj.Unit);
                s = obj.Report.Summary(obj.Report.Summary.Cohort==name & obj.Report.Summary.Unit==obj.Unit,:);
                p = curve.Points;
                hRoc = plot(ax(1),p.FalsePositiveRate,p.Recall,'Color',color,'LineWidth',S.LineWidth,'DisplayName',name);
                patworks.plotting.internal.attachDataTips(hRoc,{'Cohort',name},XLabel='FPR',YLabel='Sensitivity');
                % Post-threshold precision applies to the preceding recall interval.
                if height(p)>1 && any(isfinite(p.Recall))
                    px = [p.Recall(1);repelem(p.Recall(2:end),2)];
                    py = [repelem(p.Precision(2:end),2);p.Precision(end)];
                    hPr = plot(ax(2),px,py,'Color',color,'LineWidth',S.LineWidth,'DisplayName',name);
                    patworks.plotting.internal.attachDataTips(hPr,{'Cohort',name},XLabel='Recall',YLabel='Precision');
                end
                plot(ax(1),1-s.Specificity,s.Sensitivity,'o','Color','white','MarkerSize',7, ...
                    'MarkerFaceColor',color,'LineWidth',0.8,'HandleVisibility','off');
                plot(ax(2),s.Sensitivity,s.Precision,'o','Color','white','MarkerSize',7, ...
                    'MarkerFaceColor',color,'LineWidth',0.8,'HandleVisibility','off');
                positions = find(obj.Report.Rows.Cohort==name);
                [~,outcomes] = ismember(obj.Report.Rows.Outcome(positions),labels);
                hDec = scatter(ax(3),positions,outcomes,36,color,'filled', ...
                    'MarkerFaceAlpha',0.82,'MarkerEdgeColor','white','LineWidth',0.5, ...
                    'Tag','DetectionOutcome','UserData',positions, ...
                    'ButtonDownFcn',@(src,event)obj.clicked(src,event));
                patworks.plotting.internal.attachDataTips(hDec, ...
                    {'Cohort',repmat(name,numel(positions),1); ...
                     'Original row',obj.Report.Rows.OriginalRow(positions); ...
                     'Outcome',obj.Report.Rows.Outcome(positions)}, ...
                    XLabel='Observation',YLabel='Outcome code');
            end
            plot(ax(1),[0 1],[0 1],'--','Color',patworks.plotting.internal.colorRgb(S.ZeroLineColor), ...
                'LineWidth',1.0,'HandleVisibility','off');
            title(ax(1),"ROC by "+obj.Unit,'FontWeight','bold'); xlabel(ax(1),'False-positive rate'); ylabel(ax(1),'Sensitivity');
            title(ax(2),"Precision-recall by "+obj.Unit,'FontWeight','bold'); xlabel(ax(2),'Recall'); ylabel(ax(2),'Precision');
            set(ax(1:2),'XLim',[-.025 1.025],'YLim',[-.025 1.025]);
            patworks.plotting.internal.enableInteractiveLegend(ax(1),'Location','southeast');
            title(ax(3),'Row decisions at the fixed threshold','FontWeight','bold');
            xlabel(ax(3),'Observation in input order'); ylabel(ax(3),'Outcome');
            yticks(ax(3),1:numel(labels)); yticklabels(ax(3),labels); ylim(ax(3),[.5 5.5]);
            xlabel(ax(4),obj.AxisLabel); ylabel(ax(4),'Intensity');
            obj.drawSelection();
        end

        function map = getSampleMap(obj)
            %getSampleMap - Return stable identities and input positions
            map = obj.Report.Rows(:,{'Cohort','OriginalRow'});
            map.InputRow = (1:height(map))';
        end

        function selected = selectSamples(obj,keys,rows)
            %selectSamples - Select source rows using one cohort or keys
            map = obj.getSampleMap();
            if nargin==3
                cohort = string(keys);
                if ~isscalar(cohort)
                    error('patworks:plotting:DetectionSelection','Specify one cohort and its original rows.');
                end
                validateattributes(rows,{'numeric'},{'real','finite','integer','positive','vector'});
                keys = table(repmat(cohort,numel(rows),1),double(rows(:)), ...
                    'VariableNames',{'Cohort','OriginalRow'});
            elseif isempty(keys)
                keys = map([],[1 2]);
            elseif isstruct(keys) && all(isfield(keys,{'Cohort','OriginalRow'}))
                keys = struct2table(keys(:));
                keys.Cohort = string(keys.Cohort);
            else
                error('patworks:plotting:DetectionSelection','Supply cohort and original rows, or an array of identity structs.');
            end
            [known,positions] = ismember(keys(:,{'Cohort','OriginalRow'}),map(:,{'Cohort','OriginalRow'}));
            if ~all(known)
                error('patworks:plotting:DetectionSelection','The supplied identity is absent from the report.');
            end
            positions = unique(positions,'stable');
            next = table2struct(map(positions,:));
            changed = ~isequal(obj.Selection(:),next(:));
            obj.Selection = next;
            obj.drawSelection();
            if changed, notify(obj,'SelectionChanged'); end
            selected = obj.exportSelected();
        end

        function selected = exportSelected(obj)
            %exportSelected - Return truth, score, decision and source identity
            selected = obj.Report.Rows([obj.Selection.InputRow],:);
        end

        function closeFigures(obj)
            %closeFigures - Close the figure owned by this view
            delete(obj.Figure(isgraphics(obj.Figure)));
            obj.Axes = gobjects(0);
            obj.Figure = gobjects(0);
            obj.Highlight = gobjects(0);
        end

        function delete(obj)
            obj.closeFigures();
        end
    end
    methods (Access=private)
        function clicked(obj,src,event)
            % Native callbacks supply a crossing point. DataIndex also
            % supports programmatic point selection and graphics testing.
            if (isstruct(event) && isfield(event,'DataIndex')) || (isobject(event) && isprop(event,'DataIndex'))
                j = event.DataIndex;
            else
                point = event.IntersectionPoint;
                dx = (src.XData(:)-point(1))/diff(src.Parent.XLim);
                dy = (src.YData(:)-point(2))/diff(src.Parent.YLim);
                [~,j] = min(dx.^2+dy.^2);
            end
            input = src.UserData(j);
            rows = input;
            if strcmp(obj.Figure.SelectionType,'extend')
                rows = [obj.Selection.InputRow];
                if ismember(input,rows), rows(rows==input)=[]; else, rows(end+1)=input; end
            end
            map = obj.getSampleMap();
            obj.selectSamples(table2struct(map(rows,:)));
        end

        function drawSelection(obj)
            if isempty(obj.Axes) || ~all(isgraphics(obj.Axes)), return; end
            delete(obj.Highlight(isgraphics(obj.Highlight)));
            ax = obj.Axes(4);
            cla(ax);
            rows = [obj.Selection.InputRow];
            if isempty(rows)
                title(ax,'Select a row decision to inspect its spectrum');
                return
            end
            selected = obj.exportSelected();
            [~,codes] = ismember(selected.Outcome,["TN","FP","FN","TP","no-call"]);
            obj.Highlight = scatter(obj.Axes(3),rows,codes,72,'k', ...
                'LineWidth',1.6,'HitTest','off','PickableParts','none');
            names = selected.Cohort+" row "+selected.OriginalRow+" ("+selected.Outcome+")";
            lines = plot(ax,obj.AxisValues,obj.Spectra(rows,:).','LineWidth',patworks.plotting.Style.LineWidth);
            for k = 1:numel(lines)
                patworks.plotting.internal.attachDataTips(lines(k),{'Spectrum',names(k)}, ...
                    XLabel=obj.AxisLabel,YLabel='Intensity');
            end
            patworks.plotting.internal.enableInteractiveLegend(ax,lines,names,'Location','best');
            title(ax,'Selected source spectra','FontWeight','bold');
        end
    end
end
