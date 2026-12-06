function [fig, ax, handles] = plotDesignSpace(ds, options)
    %plotDesignSpace - Map the probability of meeting all specifications over two factors
    %   Lower-level drawing function; for design points over a fitted
    %   response surface use patworks.plot.designSpace. [FIG, AX, H] =
    %   patworks.plotting.plotDesignSpace(DS) draws the joint probability of
    %   meeting every specification from patworks.doe.designSpaceMC as
    %   filled contours, with the design-space boundary at DS.MinProbability
    %   and the most reliable operating point (a line plot for one factor).
    %
    %   Options:
    %       DesignRuns     - table of runs to overlay (e.g. plan.PhysicalRuns)
    %       ShowOptimum    - mark the best operating point (default true)
    %       ShowMetrics    - draw the summary box (default true)
    %       Parent         - axes to draw into (default a new figure)
    %       Title          - axes title (default automatic)
    %       Visible        - "on" (default) or "off"
    %
    %   Notes:
    %       Axes= is a deprecated alias of Parent= (warns once per session).
    %       ShowMetricsBox= is a deprecated alias of ShowMetrics= (warns once per session).
    %
    %   Example:
    %       factors = patworks.doe.FactorSchema(["Temperature","pH"], Bounds=[20 80; 4 8]);
    %       plan = patworks.doe.design(factors, Replicates=2);
    %       runs = plan.PhysicalRuns;
    %       y = 2 + 0.05*runs.Temperature - 0.3*runs.pH + 0.1*sin((1:height(runs)).');
    %       model = patworks.doe.fitResponseSurface(factors, runs, y);
    %       ds = patworks.doe.designSpaceMC(model, [1 Inf], GridSize=21, NumSimulations=500);
    %       [fig, ax] = patworks.plotting.plotDesignSpace(ds, DesignRuns=runs, Visible="off");
    %
    %   See also patworks.doe.designSpaceMC, patworks.plot.designSpace

    arguments
        ds (1,1) struct
        options.Parent = []
        options.Axes   % deprecated alias of Parent
        options.DesignRuns = []
        options.ShowOptimum (1,1) logical = true
        options.ShowMetrics (1,1) logical = true
        options.ShowMetricsBox (1,1) logical   % deprecated alias of ShowMetrics
        options.Title string = ""
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options = patworks.internal.deprecatedOption(options, "Axes", "Parent", "patworks.plotting.plotDesignSpace", []);
    options = patworks.internal.deprecatedOption(options, "ShowMetricsBox", "ShowMetrics", "patworks.plotting.plotDesignSpace", true);
    options.Visible = patworks.internal.onOff(options.Visible);

    if ~all(isfield(ds, {'JointProbability','MinProbability','PlotFactors','Axis1'}))
        error('patworks:plotting:InvalidDesignSpace', ...
            'Supply a struct returned by patworks.doe.designSpaceMC.');
    end

    S = patworks.plotting.Style;
    tab10 = patworks.plotting.internal.colorMap('tab10');
    virMap = patworks.plotting.internal.colorMap('viridis');
    redThreshold = patworks.plotting.internal.colorRgb(S.ThresholdColor);

    if isempty(options.Parent)
        [fig, ax] = patworks.plotting.setupFigure(FigSize=[8.8 6.4], Visible=options.Visible);
    else
        ax = options.Parent;
        fig = ancestor(ax, 'figure');
    end

    is2D = ~isempty(ds.Axis2);
    handles = struct('ContourFill', gobjects(0), 'Boundary', gobjects(0), ...
        'Optimum', gobjects(0), 'Runs', gobjects(0), 'Colorbar', gobjects(0), ...
        'MetricsBox', gobjects(0));

    if is2D
        patworks.plotting.internal.styleAxes(ax, Mode="image");
        hold(ax, 'on');
        levels = linspace(0, 1, 21);
        [~, hFill] = contourf(ax, ds.Grid1, ds.Grid2, ds.JointProbability, levels, 'LineStyle', 'none');
        hFill.Annotation.LegendInformation.IconDisplayStyle = 'off';
        handles.ContourFill = hFill;
        colormap(ax, virMap);
        clim(ax, [0 1]);

        % ICH Q8 Design Space acceptance boundary in tab10 red
        if any(ds.JointProbability(:) >= ds.MinProbability) && any(ds.JointProbability(:) < ds.MinProbability)
            [~, hBound] = contour(ax, ds.Grid1, ds.Grid2, ds.JointProbability, ...
                [ds.MinProbability ds.MinProbability], 'LineColor', redThreshold, ...
                'LineWidth', 2.4, 'DisplayName', sprintf('Design Space (P = %.0f%%)', 100*ds.MinProbability));
            handles.Boundary = hBound;
        end

        if ~isempty(options.DesignRuns) && istable(options.DesignRuns)
            f1 = char(ds.PlotFactors(1));
            f2 = char(ds.PlotFactors(2));
            if all(ismember({f1, f2}, options.DesignRuns.Properties.VariableNames))
                hRuns = scatter(ax, options.DesignRuns.(f1), options.DesignRuns.(f2), ...
                    52, 'o', 'MarkerFaceColor', 'white', 'MarkerEdgeColor', [0.15 0.15 0.15], ...
                    'LineWidth', 1.3, 'DisplayName', 'DoE Runs');
                patworks.plotting.internal.attachDataTips(hRuns, ...
                    {'Run', (1:height(options.DesignRuns)).'}, XLabel=f1, YLabel=f2);
                handles.Runs = hRuns;
            end
        end

        if options.ShowOptimum
            f1 = char(ds.PlotFactors(1));
            f2 = char(ds.PlotFactors(2));
            optX = ds.BestOperatingPoint.(f1);
            optY = ds.BestOperatingPoint.(f2);
            optP = ds.BestOperatingPoint.JointProbability;
            hOpt = plot(ax, optX, optY, 'p', 'MarkerSize', 13, ...
                'MarkerFaceColor', tab10(2,:), 'MarkerEdgeColor', [0.15 0.15 0.15], ...
                'LineWidth', 1.2, 'DisplayName', sprintf('Peak Reliability (%.1f%%)', 100*optP));
            patworks.plotting.internal.attachDataTips(hOpt, ...
                {'Joint P(in spec)', optP}, XLabel=f1, YLabel=f2);
            handles.Optimum = hOpt;
        end

        cb = colorbar(ax);
        cb.Label.String = 'Joint Compliance Probability P(all CQAs in spec)';
        cb.Label.FontName = S.FontName;
        cb.Label.FontSize = S.ColorbarFontSize;
        cb.FontName = S.FontName;
        cb.FontSize = S.ColorbarFontSize;
        handles.Colorbar = cb;

        xlabel(ax, axisLabelText(ds.PlotFactors(1), ds.PlotFactorUnits(1)), ...
            'FontName', S.FontName, 'Interpreter', 'none');
        ylabel(ax, axisLabelText(ds.PlotFactors(2), ds.PlotFactorUnits(2)), ...
            'FontName', S.FontName, 'Interpreter', 'none');
        xlim(ax, [min(ds.Axis1), max(ds.Axis1)]);
        ylim(ax, [min(ds.Axis2), max(ds.Axis2)]);
    else
        patworks.plotting.internal.styleAxes(ax, Mode="spectral");
        hold(ax, 'on');
        hLine = plot(ax, ds.Axis1(:), ds.JointProbability(:), '-', ...
            'Color', tab10(1,:), 'LineWidth', 2.0, 'DisplayName', 'Joint P(all CQAs in spec)');
        patworks.plotting.internal.attachDataTips(hLine, {}, ...
            XLabel=ds.PlotFactors(1), YLabel="Joint Probability");
        handles.ContourFill = hLine;
        hBound = yline(ax, ds.MinProbability, '--', 'Color', redThreshold, 'LineWidth', 1.6, ...
            'DisplayName', sprintf('Min Reliability (%.0f%%)', 100*ds.MinProbability));
        handles.Boundary = hBound;
        xlabel(ax, axisLabelText(ds.PlotFactors(1), ds.PlotFactorUnits(1)), ...
            'FontName', S.FontName, 'Interpreter', 'none');
        ylabel(ax, 'Joint Compliance Probability', 'FontName', S.FontName);
        ylim(ax, [0 1.04]);
    end

    if strlength(options.Title) > 0
        ttl = options.Title;
    else
        ttl = sprintf('Monte Carlo QbD Design Space (%s, %d CQAs)', ...
            ds.Mode, numel(ds.ResponseNames));
    end
    title(ax, ttl, 'FontName', S.FontName, 'FontSize', S.TitleFontSize, ...
        'FontWeight', 'bold', 'Interpreter', 'none');

    lgdKids = [handles.Boundary(:); handles.Runs(:); handles.Optimum(:)];
    lgdKids = lgdKids(isgraphics(lgdKids));
    if ~isempty(lgdKids)
        lgd = legend(ax, lgdKids, 'Location', 'southoutside', 'Orientation', 'horizontal');
        patworks.plotting.internal.enableInteractiveLegend(lgd);
    end

    if options.ShowMetrics
        lines = [ ...
            sprintf('CQAs: %d | MC: %d', numel(ds.ResponseNames), ds.NumSimulations), ...
            sprintf('P >= %.0f%%: %.1f%% of grid', 100*ds.MinProbability, 100*ds.DesignSpaceFraction), ...
            sprintf('Max P: %.1f%%', 100*ds.BestOperatingPoint.JointProbability)];
        handles.MetricsBox = patworks.plotting.internal.metricsBox(ax, lines, Location="northeast");
    end
end

function txt = axisLabelText(name, unit)
    if strlength(unit) > 0
        txt = sprintf('%s (%s)', name, unit);
    else
        txt = char(name);
    end
end
