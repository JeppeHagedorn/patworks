function probeLimits
    % Temporary: automatic limits of the performance app.
    [scan, preparation, day, lab] = ndgrid([-1; 1], [-1; 1], [-1; 1], [-1; 1]);
    result = 50 + scan(:) + 2*preparation(:) + 4*day(:) + 8*lab(:);
    study = table(repmat(50,16,1), result, findgroups(lab(:),day(:),preparation(:)), findgroups(lab(:),day(:)), findgroups(lab(:)), ...
        'VariableNames', {'Reference','Result','Preparation','Day','Lab'});
    for vis = ["off" "on"]
        for limits = [40 NaN]
            app = patworks.validation.methodPerformanceApp(study, 'Visible', vis, 'ErrorLimit', limits, 'ProjectedErrorLimit', limits*1.5, 'PrecisionLimit', 100, 'NumSimulations', 0);
            say("app "+vis+" "+limits+" built", app.Figure);
            drawnow; say("drawnow", app.Figure);
            pause(2); drawnow; say("after 2 s", app.Figure);
            ax = findall(app.Figure,'Type','axes');
            for a = ax', a.XLimMode = 'auto'; a.YLimMode = 'auto'; end
            say("modes set again", app.Figure);
            delete(app.Figure);
        end
    end
    % The same drawing in a bare uiaxes, with and without a grid and a tab.
    a = patworks.validation.assessMethodPerformance(study, 'ErrorLimit', 40, 'ProjectedErrorLimit', 60, 'PrecisionLimit', 100, 'NumSimulations', 0);
    for kind = ["bare" "grid" "tab"]
        f = uifigure('Visible','off','Position',[100 80 1120 730]); p = f;
        if kind == "tab", p = uitab(uitabgroup(f)); end
        if kind ~= "bare", p = uigridlayout(p,[1 2]); end
        e = uiaxes(p); q = uiaxes(p);
        patworks.validation.internal.drawPerformance(a, a.Agreement.Condition(1), e, q);
        say(kind+" built", f); drawnow; say(kind+" drawnow", f);
        cla(e,'reset'); hold(e,'on'); scatter(e, 50*ones(16,1), result-50); say(kind+" scatter only", f);
        yline(e, 60); say(kind+" with line", f); drawnow; say(kind+" with line drawnow", f);
        delete(f);
    end
end
function say(name, f)
    ax = findall(f,'Type','axes');
    for k = 1:numel(ax)
        a = ax(k);
        fprintf('PROBE %s | %s | X %s %s Y %s %s %s | children %d visible %s\n', name, string(a.Title.String), mat2str(a.XLim,4), a.XLimMode, mat2str(a.YLim,4), a.YLimMode, a.YLimitMethod, numel(allchild(a)), a.Visible);
    end
end
