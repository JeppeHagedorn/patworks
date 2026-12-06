function [available,reason]=mathworksAvailable(method)
    %mathworksAvailable - Check whether MATLAB's shapley or lime explainer can be used
    %   [TF, REASON] = patworks.explain.mathworksAvailable(METHOD) returns true
    %   when Statistics and Machine Learning Toolbox is available and METHOD
    %   ("shapley", the default, or "lime") resolves to the MathWorks file of
    %   the running MATLAB, not to a function of the same name elsewhere on
    %   the path. REASON explains a false result. Use it before
    %   mathworksExplain; it fits nothing and changes nothing.
    %
    %   Example:
    %       [tf, reason] = patworks.explain.mathworksAvailable("shapley");
    %       if tf, disp("shapley is available"), else, disp(reason), end
    %
    %   See also patworks.explain.mathworksExplain, patworks.explain.permutationShapley
    arguments
        method {mustBeTextScalar,mustBeMember(method,["shapley","lime"])}="shapley"
    end
    [statistics,~]=patworks.compose.MatlabEstimator.isAvailable();
    expected=fullfile(matlabroot,'toolbox','stats','responsible',char(string(method)+".m"));
    actual=which(char(method));
    available=statistics && ~isempty(actual) && strcmpi( ...
        strrep(actual,'\','/'),strrep(expected,'\','/'));
    reason="";
    if ~available
        reason="Requires a licensed Statistics and Machine Learning Toolbox and the unshadowed MathWorks "+ ...
            string(method)+" provider from the active MATLAB installation.";
    end
end
