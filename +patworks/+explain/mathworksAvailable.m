function [available,reason]=mathworksAvailable(method)
    %mathworksAvailable - Check an installed, unshadowed MATLAB XAI provider
    %   [TF,REASON] = mathworksAvailable(METHOD) checks "shapley" or "lime"
    %   in the active MATLAB release's Statistics responsible-AI folder.
    %   No model is fitted, license acquired or search path changed.
    %
    %   See also mathworksExplain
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
