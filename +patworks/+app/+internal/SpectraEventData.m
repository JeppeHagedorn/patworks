classdef SpectraEventData < event.EventData
    %SpectraEventData - Event data of the SpectraView events
    %   DATA.Indices holds the spectra (rows of the view's data) the event
    %   is about: the clicked spectrum (SpectrumClicked) or the spectra
    %   that cross a brushed box (SpectraBrushed). DATA.Range holds the
    %   brushed axis range [low high] in axis units (RangeBrushed; [] for
    %   the other events). DATA.Additive is true when the gesture adds to
    %   the current selection instead of replacing it (Shift+click and
    %   Shift+drag; false for a plain click and for RangeBrushed).
    %
    %   Example:
    %       data = patworks.app.internal.SpectraEventData([2 5], [], true);
    %       disp(data.Indices)
    %
    %   See also patworks.app.internal.SpectraView

    properties (SetAccess = private)
        Indices = zeros(1, 0)       % Rows of the spectra
        Range = []                  % [low high] in axis units
        Additive (1,1) logical = false   % Add to the selection (Shift held)
    end

    methods
        function data = SpectraEventData(indices, range, additive)
            arguments
                indices = zeros(1, 0)
                range = []
                additive (1,1) logical = false
            end
            data.Indices = reshape(double(indices), 1, []);
            data.Range = reshape(double(range), 1, []);
            data.Additive = additive;
        end
    end
end
