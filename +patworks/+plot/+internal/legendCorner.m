function location = legendCorner(ax, cardHandle)
    %legendCorner - Legend location that keeps clear of a metrics card
    %   LOC = legendCorner(AX,CARD) returns "best" when CARD is empty (MATLAB
    %   then places the legend away from the data). With a card, it returns
    %   the emptiest corner of AX that the card does not occupy: "best" only
    %   avoids data, so it can put the legend on top of the card text. Axes
    %   with a fixed data aspect always get a named corner: there "best" can
    %   put the legend over the frame and the tick labels.
    %
    %   See also patworks.plot.internal.card, patworks.plotting.internal.chooseCorner
    location = "best";
    if isempty(cardHandle) || ~isgraphics(cardHandle, 'text')
        if string(ax.DataAspectRatioMode) == "manual"
            location = patworks.plotting.internal.chooseCorner(ax);
        end
        return
    end
    location = patworks.plotting.internal.chooseCorner(ax, ...
        Exclude=cardRegion(cardHandle));
end

function region = cardRegion(handle)
    % metricsBox anchors the card by its alignment: left/right/centre and top/bottom.
    if strcmpi(handle.VerticalAlignment, 'top')
        vertical = "north";
    else
        vertical = "south";
    end
    switch lower(string(handle.HorizontalAlignment))
        case "left"
            region = vertical + "west";
        case "right"
            region = vertical + "east";
        otherwise
            % A centred card spans the middle of its edge and reaches into
            % both corners of a narrow axes; leave those corners to it.
            region = [vertical, vertical + "west", vertical + "east"];
    end
end
