classdef SpectraEventData < event.EventData
    %SpectraEventData - Event data of the SpectraView events
    %   DATA.Indices holds the spectra (rows of the view's data) the event
    %   is about: the clicked spectrum (SpectrumClicked) or the spectra
    %   that cross a brushed box (SpectraBrushed). DATA.Range holds the
    %   brushed axis range [low high] in axis units (RangeBrushed; [] for
    %   the other events).
    %
    %   Example:
    %       data = patworks.app.internal.SpectraEventData([2 5], []);
    %       disp(data.Indices)
    %
    %   See also patworks.app.internal.SpectraView

    properties (SetAccess = private)
        Indices = zeros(1, 0)   % Rows of the spectra
        Range = []              % [low high] in axis units
    end

    methods
        function data = SpectraEventData(indices, range)
            data.Indices = reshape(double(indices), 1, []);
            data.Range = reshape(double(range), 1, []);
        end
    end
end
