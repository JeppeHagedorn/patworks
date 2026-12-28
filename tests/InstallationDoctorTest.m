classdef InstallationDoctorTest < matlab.unittest.TestCase
    methods (TestClassSetup)
        function isolatedRoot(testCase)
            before = path;
            testCase.addTeardown(@() path(before));
            root = fileparts(fileparts(mfilename('fullpath')));
            for folder=reshape(split(string(path),pathsep),1,[])
                if strlength(folder)>0 && ~strcmpi(folder,root) && isfolder(fullfile(folder,'+patworks'))
                    rmpath(folder);
                end
            end
            addpath(root);
            testCase.applyFixture(matlab.unittest.fixtures.WorkingFolderFixture);
        end
    end

    methods (Test)
        function publicReportIsRedactedAndReadOnly(testCase)
            oldFolder = pwd;
            oldPath = path;
            oldRng = rng;
            before = findall(groot,'Type','figure');
            h = patworks.doctor();
            testCase.verifyEqual(h.Status,"ok");
            testCase.verifyEqual(h.RootCount,1);
            testCase.verifyEmpty(h.DamagedFiles);
            testCase.verifyTrue(all(h.Providers.FromThisCopy(~h.Providers.Optional)));
            testCase.verifyFalse(ismember("Folder",string(h.Roots.Properties.VariableNames)));
            testCase.verifyFalse(ismember("ResolvedFile",string(h.Providers.Properties.VariableNames)));
            testCase.verifyFalse(contains(jsonencode(h),oldFolder));
            testCase.verifyEqual(pwd,oldFolder);
            testCase.verifyEqual(path,oldPath);
            testCase.verifyEqual(rng,oldRng);
            testCase.verifyEqual(findall(groot,'Type','figure'),before);
        end

        function noOutputPrintsTheSummaryWithoutAns(testCase)
            text = string(evalc('patworks.doctor'));
            testCase.verifySubstring(text,"PATworks ok (1 roots)");
            testCase.verifyFalse(contains(text,"ans ="),text);
        end

        function emptyFilesOfThisCopyAreReported(testCase)
            % A copy of doctor under a new name checks the folder it lies in.
            root = damagedCopy(testCase,'+patworks/doctor.m','+patworks/damagedDoctor.m');
            contents = "+patworks/Contents.m";
            core = "+patworks/+internal/parallelPlan.m";
            mkdir(fullfile(root,'+patworks','+internal'));

            writeText(root,contents,"");
            h = patworks.damagedDoctor();
            testCase.verifyEqual(h.Status,"incomplete");
            testCase.verifyEqual(h.DamagedFiles,contents);
            testCase.verifySubstring(h.Action,"install the toolbox again");
            testCase.verifyFalse(contains(jsonencode(h),jsonencode(root)));
            text = string(evalc('patworks.damagedDoctor'));
            testCase.verifySubstring(text,"PATworks incomplete");
            testCase.verifySubstring(text,contents);

            writeText(root,contents,"% Version 9.8.7");
            writeText(root,core,string(newline)+"  ");
            h = patworks.damagedDoctor();
            testCase.verifyEqual(h.Status,"incomplete");
            testCase.verifyEqual(h.DamagedFiles,core);

            writeText(root,contents,"% No number here");
            h = patworks.damagedDoctor();
            testCase.verifyEqual(h.DamagedFiles,[contents;core]);

            writeText(root,contents,"% Version 9.8.7");
            writeText(root,core,"function parallelPlan, end");
            h = patworks.damagedDoctor();
            testCase.verifyEmpty(h.DamagedFiles);
        end

        function versionWarnsOnceWhenItCannotBeRead(testCase)
            % A copy of version under a new name reads the Contents.m beside it.
            root = damagedCopy(testCase,'+patworks/version.m','copiedVersion.m');
            writeText(root,"Contents.m","");
            value = testCase.verifyWarning(@() copiedVersion(),'patworks:version:Unreadable');
            testCase.verifyEqual(value,"unknown");
            value = testCase.verifyWarningFree(@() copiedVersion());
            testCase.verifyEqual(value,"unknown");
            writeText(root,"Contents.m","% Version 9.8.7 (R2026b)");
            testCase.verifyEqual(copiedVersion(),"9.8.7");
        end

        function versionWarnsWithoutContents(testCase)
            damagedCopy(testCase,'+patworks/version.m','versionAlone.m');
            value = testCase.verifyWarning(@() versionAlone(),'patworks:version:Unreadable');
            testCase.verifyEqual(value,"unknown");
        end

        function secondRootIsVisibleWithoutTakingOver(testCase)
            blank = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            mkdir(fullfile(blank.Folder,'+patworks'));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(blank.Folder));
            h = patworks.doctor(IncludePaths=true);
            testCase.verifyEqual(h.Status,"multiple-roots");
            testCase.verifyEqual(h.RootCount,2);
            testCase.verifyTrue(any(h.Roots.Folder==string(blank.Folder)));
        end

        function currentFolderCanSupplyOneUnexpectedFunction(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.WorkingFolderFixture);
            folder = fullfile(pwd,'+patworks','+internal');
            mkdir(folder);
            writelines(["function p = parallelPlan(varargin)"; ...
                "error('fixture:mustNotRun','Provider must never execute.')";"end"], ...
                fullfile(folder,'parallelPlan.m'));
            rehash
            h = patworks.doctor();
            testCase.verifyEqual(h.Status,"mixed-providers");
            testCase.verifyTrue(h.Roots.CurrentFolder(1));
            testCase.verifyEqual(h.Providers.Root(h.Providers.Name=="patworks.internal.parallelPlan"),"root-1");
            testCase.verifyFalse(h.Providers.FromThisCopy(h.Providers.Name=="patworks.internal.parallelPlan"));
        end

        function newLessonFromAnotherCopyIsReported(testCase)
            % The missing-data lesson of wave 5 is sampled (optional).
            testCase.applyFixture(matlab.unittest.fixtures.WorkingFolderFixture);
            writelines(["function beerMissingBands";"end"],fullfile(pwd,'beerMissingBands.m'));
            rehash
            h = patworks.doctor();
            row = h.Providers.Name=="beerMissingBands";
            testCase.verifyTrue(h.Providers.Optional(row));
            testCase.verifyFalse(h.Providers.FromThisCopy(row));
            testCase.verifyEqual(h.Status,"mixed-providers");
        end
    end
end

function root = damagedCopy(testCase,source,target)
    % One file of the toolbox as TARGET in a new current folder.
    testCase.applyFixture(matlab.unittest.fixtures.WorkingFolderFixture);
    root = pwd;
    mkdir(fullfile(root,'+patworks'));
    toolbox = fileparts(fileparts(mfilename('fullpath')));
    copyfile(fullfile(toolbox,source),fullfile(root,target));
    rehash
end

function writeText(root,file,text)
    % writelines would end an empty file with a line break.
    id = fopen(fullfile(root,file),'w');
    fprintf(id,'%s',text);
    fclose(id);
end
