function varargout = regressionInfluence(varargin)
    %regressionInfluence - Old name of patworks.diagnostics.regressionInfluence, kept for compatibility
    %   Moved to patworks.diagnostics.regressionInfluence; this name is kept for
    %   compatibility. D = patworks.inspector.regressionInfluence(MODEL, XCAL, YCAL, ...)
    %   passes every input to patworks.diagnostics.regressionInfluence and returns its
    %   outputs unchanged. New code should call
    %   patworks.diagnostics.regressionInfluence, which needs no GUI.
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       model = fit(patworks.regression.PLS(NumComponents=3), cal);
    %       D = patworks.inspector.regressionInfluence(model, cal.X, cal.Y);
    %       isequaln(D, patworks.diagnostics.regressionInfluence(model, cal.X, cal.Y))
    %
    %   See also patworks.diagnostics.regressionInfluence
    [varargout{1:max(nargout,1)}] = patworks.diagnostics.regressionInfluence(varargin{:});
end
