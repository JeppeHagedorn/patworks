function varargout = modelContributions(varargin)
    %modelContributions - Old name of patworks.diagnostics.modelContributions, kept for compatibility
    %   Moved to patworks.diagnostics.modelContributions; this name is kept for
    %   compatibility. DATA = patworks.inspector.modelContributions(MODEL, X, ...)
    %   passes every input to patworks.diagnostics.modelContributions and returns its
    %   outputs unchanged. New code should call
    %   patworks.diagnostics.modelContributions, which needs no GUI.
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       model = fit(patworks.regression.PLS(NumComponents=3), cal);
    %       C = patworks.inspector.modelContributions(model, cal.X);
    %       isequaln(C, patworks.diagnostics.modelContributions(model, cal.X))
    %
    %   See also patworks.diagnostics.modelContributions
    [varargout{1:max(nargout,1)}] = patworks.diagnostics.modelContributions(varargin{:});
end
