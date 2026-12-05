function result = GettingStarted
    %GettingStarted - Run the introductory native model selection workflow
    %   RESULT = patworks.GettingStarted compares preprocessing and PLS
    %   candidates using grouped calibration folds, then evaluates separate
    %   test groups. No Python or optional toolbox is required.
    %
    %   The workflow runs from its own examples folder to avoid same-name
    %   files in the caller's folder. The caller's folder and path are
    %   restored on return and on error. Figures are visible in desktop
    %   MATLAB and hidden in batch. The result retains their handles.
    %   The walkthrough pauses interactively and narrates in batch.
    %
    %   See also patworks.setup, patworks.Pipeline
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
