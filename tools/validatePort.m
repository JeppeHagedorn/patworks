function results = validatePort
    %validatePort - Run static analysis and tests for the MATLAB port
    %   RESULTS = validatePort writes artifacts/validation.json and runs
    %   the MATLAB test suite, including optional PLS_Toolbox tests.
    %
    %   See also checkcode, runtests, assertSuccess
    projectFolder = fileparts(fileparts(mfilename('fullpath')));
    addpath(projectFolder);
    folders = {'+patworks','tests','examples','tools'};
    diagnostics = struct('file', {}, 'issues', {});
    for folderIndex = 1:numel(folders)
        files = dir(fullfile(projectFolder, folders{folderIndex}, '**', '*.m'));
        for fileIndex = 1:numel(files)
            fileName = fullfile(files(fileIndex).folder, files(fileIndex).name);
            diagnostics(end+1) = struct('file',fileName, ...
                'issues',checkcode(fileName,'-struct')); %#ok<AGROW>
        end
    end
    testFiles = dir(fullfile(projectFolder,'tests','**','*Test.m'));
    suites = cell(1,numel(testFiles));
    for fileIndex = 1:numel(testFiles)
        suites{fileIndex} = matlab.unittest.TestSuite.fromFile( ...
            fullfile(testFiles(fileIndex).folder,testFiles(fileIndex).name));
    end
    suite = [suites{:}];
    results = run(suite);
    report = struct('release',version('-release'), 'testFileCount',numel(testFiles), ...
        'testCount',numel(results), ...
        'passed',sum([results.Passed]), 'failed',sum([results.Failed]), ...
        'incomplete',sum([results.Incomplete]), 'diagnostics',diagnostics);
    reportFolder = fullfile(projectFolder, 'artifacts');
    if ~isfolder(reportFolder)
        mkdir(reportFolder);
    end
    reportFile = fullfile(reportFolder, 'validation.json');
    fileID = fopen(reportFile, 'w', 'n', 'UTF-8');
    assert(fileID ~= -1, 'patworks:ReportWriteFailed', 'Could not open report.');
    cleanup = onCleanup(@() fclose(fileID));
    fprintf(fileID, '%s', jsonencode(report, PrettyPrint=true));
    assertSuccess(results);
end
