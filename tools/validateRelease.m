function validateRelease
    %validateRelease - Execute release quality gates and the complete gallery
    %   validateRelease prints the build dependency chain, runs code checks,
    %   the complete test suite and coverage reporting, then all demos.
    %   It stops at a failing gate and does not package or install an add-on.
    %
    %   See also buildtool, buildToolbox, runDemos
    root = fileparts(fileparts(mfilename('fullpath')));
    originalPath = path; cleanup = onCleanup(@() path(originalPath));
    addpath(root,fullfile(root,'examples'));
    plan = matlab.buildtool.Plan.load(fullfile(root,'buildfile.m'));
    names = {'check','discovery','test','coverage','package'};
    for index=1:numel(names)
        fprintf('Task %s depends on: %s\n',names{index}, ...
            strjoin(plan(names{index}).Dependencies,', '));
    end
    buildtool coverage
    runDemos;
end
