function probeLimits
    % Temporary: sizes of axes and texts in hidden figures.
    fprintf('PROBE screen %s ppi %g\n', mat2str(get(groot,'ScreenSize')), get(groot,'ScreenPixelsPerInch'));
    for sz = {[4 3], [8.6 5]}
        [fig, ax] = patworks.plotting.setupFigure(FigSize=sz{1}, Visible="off");
        show('new', fig, ax);
        t = text(ax, 0.5, 0.5, 'none', 'FontSize', 9, 'VerticalAlignment', 'bottom'); say(t, 'text 9 pt before drawnow');
        drawnow; say(t, 'text 9 pt after drawnow'); show('drawnow', fig, ax);
        patworks.plot.internal.finish(ax, "Title", "a  ·  b", "x", "Predicted (mg)"); show('short finish', fig, ax);
        say(t, 'text after short finish');
        patworks.plot.internal.finish(ax, "Title", "a  ·  b", "x", "Centred effect on the predicted concentration of original extract (% Plato)"); show('long finish', fig, ax);
        drawnow; show('drawnow', fig, ax);
    end
    [fig, ax] = patworks.plotting.setupFigure(FigSize=[9.7 5], Visible="off", Mode="default");
    hold(ax,'on'); xlim(ax,[0.7 3.95]); ylim(ax,[-0.14 1.09]); ax.XAxis.Visible='off'; ax.YAxis.Visible='off';
    a = text(ax,1,0.935,'none','HorizontalAlignment','center','VerticalAlignment','bottom','FontSize',9); say(a,'plain');
    b = text(ax,1,0.935,'none','HorizontalAlignment','center','VerticalAlignment','bottom','FontSize',9,'BackgroundColor',[1 1 1],'Margin',1); say(b,'background');
    c = text(ax,1,1.02,'Stage 1','HorizontalAlignment','center','VerticalAlignment','bottom','FontSize',10,'FontWeight','bold'); say(c,'header');
    show('stage figure', fig, ax);
    n = text(ax,0.75,-0.04,["Chosen (thick line): RMSECV 0.30 mg";"Faint lines: the next 3 best models"],'VerticalAlignment','top','FontSize',9); say(n,'note'); say(a,'plain'); 
    cb = colorbar(ax); cb.Label.String='Best RMSECV (mg), lower is better'; say(a,'with colorbar'); show('with colorbar', fig, ax);
    patworks.plot.internal.finish(ax,"Search path","grid  ·  7 models  ·  1 failed  ·  node colour = best RMSECV with that option"); say(a,'with title'); say(b,'background with title'); show('with title', fig, ax);
    drawnow; say(a,'drawnow'); show('drawnow', fig, ax);
end
function say(t, name)
    e = t.Extent; p = t.Units; t.Units='pixels'; q = t.Extent; t.Units = p;
    fprintf('PROBE   %s: extent %s pixels %s\n', name, mat2str(e,5), mat2str(q,5));
end
function show(name, fig, ax)
    fprintf('PROBE %s: figure px %s axes px %s outer %s inner %s %s font %g\n', name, mat2str(getpixelposition(fig),5), mat2str(getpixelposition(ax),5), mat2str(ax.OuterPosition,4), mat2str(ax.Position,4), ax.PositionConstraint, ax.FontSize);
end
