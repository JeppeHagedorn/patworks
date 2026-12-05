classdef (Abstract, HandleCompatible=true) Display
    %Display - Interface for native PATworks graphics displays
    %   Subclasses implement SHOW and render to create a MATLAB figure or
    %   draw onto supplied axes. isDisplayable also recognizes objects that
    %   provide both public methods without inheriting this interface.
    %
    %   See also BasePlot, isDisplayable
    methods (Abstract)
        varargout = show(obj,varargin)
        varargout = render(obj,varargin)
    end
end
