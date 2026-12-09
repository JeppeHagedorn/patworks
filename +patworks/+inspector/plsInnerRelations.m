function varargout = plsInnerRelations(varargin)
    %plsInnerRelations - Old name of patworks.diagnostics.plsInnerRelations, kept for compatibility
    %   Moved to patworks.diagnostics.plsInnerRelations; this name is kept for
    %   compatibility. DATA = patworks.inspector.plsInnerRelations(MODEL, X, Y, ...)
    %   passes every input to patworks.diagnostics.plsInnerRelations and returns its
    %   outputs unchanged. New code should call
    %   patworks.diagnostics.plsInnerRelations, which needs no GUI.
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       model = fit(patworks.regression.PLS(NumComponents=3), cal);
    %       R = patworks.inspector.plsInnerRelations(model, cal.X, cal.Y);
    %       isequaln(R, patworks.diagnostics.plsInnerRelations(model, cal.X, cal.Y))
    %
    %   See also patworks.diagnostics.plsInnerRelations
    [varargout{1:max(nargout,1)}] = patworks.diagnostics.plsInnerRelations(varargin{:});
end
