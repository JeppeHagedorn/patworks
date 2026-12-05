function handle = card(ax, lines)
    %card - The standard metrics text of patworks.plot functions
    %   H = card(AX,LINES) writes at most four lines of transparent text
    %   (no box, dark grey, slightly smaller) in the emptiest corner of AX,
    %   away from data and the legend. Use it for every metrics card so the
    %   look stays the same across plots.
    %
    %   See also patworks.plotting.internal.metricsBox
    lines = reshape(string(lines), [], 1);
    if numel(lines) > 4
        lines = lines(1:4);
    end
    handle = patworks.plotting.internal.metricsBox(ax, lines, ...
        Location="auto", Transparent=true);
end
