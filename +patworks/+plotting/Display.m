classdef (Abstract, HandleCompatible=true) Display
    %Display - Interface for objects that draw a figure (show and render)
    %   Lower-level interface used by the plotting classes and the inspectors;
    %   for a standard figure use the patworks.plot functions. A class that
    %   inherits Display must implement show (new figure) and render (draw on
    %   given axes). isDisplayable also accepts objects that have both
    %   methods without inheriting Display.
    %
    %   Example:
    %       v = patworks.plotting.ExplainedVariancePlot([0.6 0.3 0.1]);
    %       isa(v, "patworks.plotting.Display")
    %
    %   See also BasePlot, isDisplayable
    methods (Abstract)
        varargout = show(obj,varargin)
        varargout = render(obj,varargin)
    end
end
