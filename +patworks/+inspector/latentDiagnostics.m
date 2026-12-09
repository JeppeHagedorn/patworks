function varargout = latentDiagnostics(varargin)
    %latentDiagnostics - Old name of patworks.diagnostics.latentDiagnostics, kept for compatibility
    %   Moved to patworks.diagnostics.latentDiagnostics; this name is kept for
    %   compatibility. D = patworks.inspector.latentDiagnostics(MODEL, XCAL, ...)
    %   passes every input to patworks.diagnostics.latentDiagnostics and returns its
    %   outputs unchanged. New code should call
    %   patworks.diagnostics.latentDiagnostics, which needs no GUI.
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       model = fit(patworks.regression.PLS(NumComponents=3), cal);
    %       D = patworks.inspector.latentDiagnostics(model, cal.X);
    %       isequaln(D, patworks.diagnostics.latentDiagnostics(model, cal.X))
    %
    %   See also patworks.diagnostics.latentDiagnostics
    [varargout{1:max(nargout,1)}] = patworks.diagnostics.latentDiagnostics(varargin{:});
end
