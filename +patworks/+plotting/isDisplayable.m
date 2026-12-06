function tf = isDisplayable(obj)
    %isDisplayable - True if an object has show and render methods
    %   TF = patworks.plotting.isDisplayable(OBJ) returns true when OBJ is an
    %   object with public show and render methods (the Display interface),
    %   whether or not it inherits Display. Lower-level helper used by the
    %   inspectors and reports.
    %
    %   Example:
    %       patworks.plotting.isDisplayable(patworks.plotting.ExplainedVariancePlot([0.6 0.4]))
    %       patworks.plotting.isDisplayable(42)
    %
    %   See also Display, BasePlot
    arguments
        obj
    end
    tf = isobject(obj) && ismethod(obj,'show') && ismethod(obj,'render');
end
