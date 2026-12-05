function report = verifyTestDiscovery()
    %verifyTestDiscovery - Probe strict discovery with scratch test files
    %   REPORT = verifyTestDiscovery checks a valid test class, an empty
    %   test class, a malformed class and a folder containing no tests.
    %   Scratch files and the JSON result remain under artifacts. No test
    %   fixture is placed in the project's actual test folder.
    %
    %   See also strictTestDiscovery, buildtool
    root = fileparts(fileparts(mfilename('fullpath')));
    originalPath = path;
    cleanup = onCleanup(@() path(originalPath)); %#ok<NASGU>
    addpath(root,fullfile(root,'buildUtilities'));
    parent = fullfile(root,'artifacts','discovery_checks');
    if ~isfolder(parent), mkdir(parent); end
    runFolder = tempname(parent);
    mkdir(runFolder);
    [~,token] = fileparts(runFolder);
    validName = "Valid"+string(token)+"Test";
    emptyName = "Empty"+string(token)+"Test";
    malformedName = "Malformed"+string(token)+"Test";
    validFolder = fullfile(runFolder,'valid'); mkdir(validFolder);
    emptyFolder = fullfile(runFolder,'empty'); mkdir(emptyFolder);
    malformedFolder = fullfile(runFolder,'malformed'); mkdir(malformedFolder);
    absentFolder = fullfile(runFolder,'absent'); mkdir(absentFolder);
    writeText(fullfile(validFolder,validName+".m"),sprintf( ...
        'classdef %s < matlab.unittest.TestCase\nmethods (Test)\nfunction valid(~)\nend\nend\nend\n',validName));
    writeText(fullfile(emptyFolder,emptyName+".m"),sprintf( ...
        'classdef %s < matlab.unittest.TestCase\nend\n',emptyName));
    writeText(fullfile(malformedFolder,malformedName+".m"),sprintf( ...
        'classdef %s < matlab.unittest.TestCase\nthis is invalid syntax\nend\n',malformedName));
    valid = strictTestDiscovery(validFolder);
    assert(valid.TestFiles==1 && valid.Tests==1,'patworks:build:ValidDiscoveryFailed', ...
        'The valid scratch test class did not produce exactly one case.');
    report = struct('ValidClassAccepted',true, ...
        'EmptyClassError',rejection(emptyFolder), ...
        'MalformedClassError',rejection(malformedFolder), ...
        'AbsentTestsError',rejection(absentFolder),'RunFolder',string(runFolder));
    assert(report.EmptyClassError~="" && report.MalformedClassError~="" && ...
        report.AbsentTestsError=="patworks:build:NoTests", ...
        'patworks:build:InvalidDiscoveryAccepted','An invalid scratch test suite was accepted.');
    report.Passed = true;
    writeText(fullfile(parent,'summary.json'),jsonencode(report,PrettyPrint=true));
    disp(report);
end

function identifier = rejection(folder)
    identifier = "";
    try
        strictTestDiscovery(folder);
    catch problem
        identifier = string(problem.identifier);
    end
end

function writeText(file,contents)
    id = fopen(file,'w','n','UTF-8');
    if id<0, error('patworks:build:ReportWriteFailed','Could not create scratch discovery fixture.'); end
    cleanup = onCleanup(@() fclose(id)); %#ok<NASGU>
    fprintf(id,'%s',contents);
end
