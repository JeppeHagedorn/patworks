function result = GettingStarted
    %GettingStarted - Run the introductory preprocessing and PLS selection walkthrough
    %   RESULT = patworks.GettingStarted runs a short walkthrough on simulated
    %   spectra: it compares six preprocessing recipes (none, Savitzky-Golay,
    %   SNV or EMSC with Savitzky-Golay, Whittaker smoothing) with 2 and 4
    %   PLS components in grouped cross-validation, refits the best
    %   combination and evaluates it once on separate test groups. Use it as
    %   a first tour of PATworks; the guides in docs/ and the
    %   examples/demo*.m files go further.
    %
    %   RESULT has fields Name, Status, Figures (handles), Metrics, Note,
    %   Search (the plsPathSearch result), RegressionStatistics and Influence.
    %   It runs from the examples folder and restores your current folder and
    %   path afterwards, also after an error. Base MATLAB only.
    %
    %   Notes:
    %       In desktop MATLAB the walkthrough pauses between steps. Set the
    %       environment variable PATWORKS_DEMO_STEPS to "echo" to narrate
    %       without pausing (as in batch mode) or to "off" to run silently.
    %
    %   Example:
    %       previous = getenv("PATWORKS_DEMO_STEPS");
    %       setenv("PATWORKS_DEMO_STEPS", "off");
    %       result = patworks.GettingStarted;
    %       setenv("PATWORKS_DEMO_STEPS", previous);
    %       disp(result.Search.BestScore)
    %
    %   See also patworks.setup, patworks.Pipeline, patworks.modelSelection.plsPathSearch
    root = fileparts(fileparts(mfilename('fullpath')));
    originalPath = path;
    originalFolder = pwd;
    cleanup = onCleanup(@() restoreLocation(originalFolder,originalPath)); %#ok<NASGU>
    examples = fullfile(root,'examples');
    addpath(examples);
    cd(examples);
    result = demoPipelineTuning(IncludeVSN=false);
end

function restoreLocation(folder,searchPath)
    %restoreLocation - Restore the caller's folder and exact search path
    cd(folder);
    path(searchPath);
end
