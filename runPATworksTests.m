function results = runPATworksTests
    %runPATworksTests - Run the PATworks MATLAB verification suite
    %   RESULTS = runPATworksTests runs every discovered test case and
    %   requires each one to pass. The full suite exercises optional
    %   MathWorks products. See docs/CI.md for the base MATLAB profile.
    %
    %   See also patworks.setup, runtests
    projectFolder = fileparts(mfilename('fullpath'));
    originalPath = path;
    cleanup = onCleanup(@() path(originalPath));
    addpath(projectFolder,fullfile(projectFolder,'buildUtilities'));
    [~,suite] = strictTestDiscovery(fullfile(projectFolder,'tests'));
    if ~ispc
        suite = suite.selectIf(~matlab.unittest.selectors.HasTag('Windows'));
    end
    scratch = fullfile(projectFolder,'artifacts');
    if ~isfolder(scratch)
        mkdir(scratch);
    end
    results = run(suite);
    assertSuccess(results);
end
