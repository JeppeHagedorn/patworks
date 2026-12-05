function styleFigures(figures)
    %styleFigures - Apply the Learn figure font and background
    %   styleFigures(FIGURES) applies white backgrounds and Helvetica
    %   14-point text to the supplied lesson figures and their children.
    %
    %   See also newFigure, findall, set
    for index=1:numel(figures)
        patworks.plotting.internal.lightFigure(figures(index));
    end
    set(findall(figures,'-property','FontName'),'FontName','Helvetica');
    set(findall(figures,'-property','FontSize'),'FontSize',14);
end
