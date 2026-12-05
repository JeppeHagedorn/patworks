function report=writeLearnCourseManifest(options)
    %writeLearnCourseManifest - Save the current runtime course allowlist
    %   REPORT = writeLearnCourseManifest writes relative payload paths
    %   after all extended live lessons have passed validation.
    %   The Python course-pack builder independently verifies this list.
    %
    %   See also buildExtendedLearn, tbxManifest
    arguments
        options.Profile {mustBeTextScalar}="R2026b_learn_full"
    end
    profile=string(options.Profile);
    assert(~isempty(regexp(profile,'^[A-Za-z0-9][A-Za-z0-9_-]*$','once')), ...
        'patworks:learn:InvalidProfile','Use a simple validation profile name.');
    root=fileparts(fileparts(mfilename('fullpath')));
    folder=fullfile(root,'artifacts','learn_extended');
    evidence=jsondecode(fileread(fullfile(folder,'report.json')));
    assert(string(evidence.Status)=="passed" && evidence.Passed==numel(evidence.Sheets) && evidence.Failed==0, ...
        'patworks:learn:IncompleteCourse','Validate all extended lessons first.');
    original=path; cleanup=onCleanup(@() path(original)); %#ok<NASGU>
    addpath(fullfile(root,'buildUtilities'));
    discovery=strictTestDiscovery(fullfile(root,'tests'),ReportFile= ...
        fullfile(root,'artifacts','ci',profile,'discovery.json'));
    manifest=tbxManifest();
    payload=struct('Files',replace(manifest.included,'\','/'));
    writelines(string(jsonencode(payload,PrettyPrint=true)), ...
        fullfile(folder,'package_manifest.json'));
    report=struct('Passed',true,'Files',numel(payload.Files), ...
        'TestFiles',discovery.TestFiles,'TestCases',discovery.Tests);
end
