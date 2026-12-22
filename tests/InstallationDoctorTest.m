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

        function staleAppWindowFromAnotherCopyIsReported(testCase)
            % The windows added in wave 5 are sampled too.
            testCase.applyFixture(matlab.unittest.fixtures.WorkingFolderFixture);
            folder = fullfile(pwd,'+patworks','+app');
            mkdir(folder);
            writelines(["classdef Predict";"end"],fullfile(folder,'Predict.m'));
            rehash
            h = patworks.doctor();
            testCase.verifyEqual(h.Status,"mixed-providers");
            testCase.verifyTrue(all(ismember(["patworks.app.Workbench","patworks.app.Compare", ...
                "patworks.app.Predict","beerMissingBands"],h.Providers.Name)));
            testCase.verifyEqual(h.Providers.Root(h.Providers.Name=="patworks.app.Predict"),"root-1");
            testCase.verifyFalse(h.Providers.FromThisCopy(h.Providers.Name=="patworks.app.Predict"));
            testCase.verifyTrue(h.Providers.Optional(h.Providers.Name=="beerMissingBands"));
        end
    end
end
