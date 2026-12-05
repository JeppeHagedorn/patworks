function tf = isDisplayable(obj)
    %isDisplayable - Test whether an object provides show and render methods
    %   TF = isDisplayable(OBJ) checks the native display interface.
    %
    %   See also Display, BasePlot
    arguments
        obj
    end
    tf = isobject(obj) && ismethod(obj,'show') && ismethod(obj,'render');
end
