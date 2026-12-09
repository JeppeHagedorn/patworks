function varargout = summarizeWorkflow(varargin)
    %summarizeWorkflow - Old name of patworks.diagnostics.summarizeWorkflow, kept for compatibility
    %   Moved to patworks.diagnostics.summarizeWorkflow; this name is kept for
    %   compatibility. [S, JSON] = patworks.inspector.summarizeWorkflow(MODEL, XCAL, YCAL, ...)
    %   passes every input to patworks.diagnostics.summarizeWorkflow and returns its
    %   outputs unchanged. New code should call
    %   patworks.diagnostics.summarizeWorkflow, which needs no GUI.
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       model = fit(patworks.regression.PLS(NumComponents=3), cal);
    %       S = patworks.inspector.summarizeWorkflow(model, cal.X, cal.Y);
    %       disp(S.Performance.Calibration)
    %
    %   See also patworks.diagnostics.summarizeWorkflow
    [varargout{1:max(nargout,1)}] = patworks.diagnostics.summarizeWorkflow(varargin{:});
end
