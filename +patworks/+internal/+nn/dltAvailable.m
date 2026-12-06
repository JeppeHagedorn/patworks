function [available, reason] = dltAvailable()
    %dltAvailable - True when Deep Learning Toolbox can train the networks
    %   TF = dltAvailable() feature-tests the optional Deep Learning Toolbox
    %   backend: dlarray, dlfeval, dlgradient and dlconv must be on the path
    %   and the toolbox licensed. [TF,REASON] = dltAvailable() also explains
    %   why not. Nothing is assumed from the MATLAB release; CI keeps
    %   optional toolboxes off the path, so a licence alone is not enough.
    functions = {'dlarray', 'dlfeval', 'dlgradient', 'dlconv', 'extractdata'};
    found = all(cellfun(@(name) ~isempty(which(name)), functions));
    licensed = false;
    if found
        try
            licensed = license('test', 'Neural_Network_Toolbox') == 1;
        catch
            licensed = false;
        end
    end
    available = found && licensed;
    reason = "";
    if ~available
        reason = "Backend=""dlt"" needs a licensed Deep Learning Toolbox on the MATLAB path " + ...
            "(dlarray, dlfeval, dlgradient, dlconv); use Backend=""native"" or ""auto"".";
    end
end
