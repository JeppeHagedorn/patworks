classdef DOEHandoffTest < matlab.unittest.TestCase
    %DOEHandoffTest - Check stable run identities and safe exports
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(mfilename('fullpath'))));
        end
    end
    methods (Test)
        function spectraJoinByIDRatherThanInputRowPosition(testCase)
            plan=patworks.doe.design(doetest.processSchema(),Randomize=false);
            [actual,info]=patworks.doe.joinSpectra(plan, ...
                plan.RunIDs([3 1 4 2]),[30 31;10 11;40 41;20 21]);
            testCase.verifyEqual(actual,[10 11;20 21;30 31;40 41],AbsTol=1e-14);
            testCase.verifyEqual(info.ReplicateCounts,ones(4,1));
        end
        function duplicateIDsRequireExplicitReplicatePolicy(testCase)
            plan=patworks.doe.design(doetest.processSchema(),Randomize=false);
            ids=[plan.RunIDs;plan.RunIDs(1)];
            spectra=[10;20;30;40;14];
            testCase.verifyError(@() patworks.doe.joinSpectra(plan,ids,spectra), ...
                'patworks:doe:DuplicateRunID');
            [actual,info]=patworks.doe.joinSpectra(plan,ids,spectra, ...
                Replicates="mean");
            testCase.verifyEqual(actual,[12;20;30;40],AbsTol=1e-14);
            testCase.verifyEqual(info.ReplicateCounts,[2;1;1;1]);
        end
        function missingAndExtraRunIDsFailExplicitly(testCase)
            plan=patworks.doe.design(doetest.processSchema(),Randomize=false);
            testCase.verifyError(@() patworks.doe.joinSpectra(plan, ...
                plan.RunIDs(1:3),[1;2;3]),'patworks:doe:MissingRunID');
            testCase.verifyError(@() patworks.doe.joinSpectra(plan, ...
                [plan.RunIDs;"unknown"],(1:5).'),'patworks:doe:ExtraRunID');
        end
        function csvAndJsonExportWithoutOverwriting(testCase)
            fixture=testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            plan=patworks.doe.design(doetest.processSchema(),Seed=2);
            csvFile=fullfile(fixture.Folder,'runs.csv');
            jsonFile=fullfile(fixture.Folder,'plan.json');
            patworks.doe.exportPlan(plan,csvFile);
            patworks.doe.exportPlan(plan,jsonFile);
            sheet=readtable(csvFile,TextType="string");
            saved=jsondecode(fileread(jsonFile));
            testCase.verifyEqual(height(sheet),4);
            testCase.verifyEqual(sort(sheet.RunID),sort(plan.RunIDs));
            testCase.verifyEqual(string(saved.FormatVersion),"2.0");
            testCase.verifyEqual(numel(saved.Runs),4);
            testCase.verifyError(@() patworks.doe.exportPlan(plan,csvFile), ...
                'patworks:doe:FileExists');
            testCase.verifyError(@() patworks.doe.exportPlan(plan,jsonFile), ...
                'patworks:doe:FileExists');
        end
        function fractionalFactorialPlanExportsItsConfoundingAsJson(testCase)
            fixture=testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            schema=patworks.doe.FactorSchema(["Temperature","pH","Flow"], ...
                Bounds=[20 80;4 8;1 5]);
            plan=patworks.doe.design(schema,Family="fractional-factorial", ...
                Generators="a b ab",Seed=2);
            jsonFile=fullfile(fixture.Folder,'fraction.json');
            patworks.doe.exportPlan(plan,jsonFile);
            text=fileread(jsonFile); saved=jsondecode(text).Provenance;
            testCase.assertClass(saved.Confounding,'struct');
            testCase.verifySize(saved.Confounding,[6 1]);
            testCase.verifyEqual(string(fieldnames(saved.Confounding)), ...
                ["Term";"Generator";"Confounding"]);
            testCase.verifyEqual(string(saved.Confounding(3).Confounding),"Flow + Temperature:pH");
            testCase.verifyEqual(saved.Resolution,3);
            testCase.verifyEqual(string(saved.Engine),"native:fractional-factorial");
            testCase.verifyEqual(string(saved.DefiningRelation),"Temperature:pH:Flow");
            % A relation of one word is still written as a list.
            testCase.verifyNotEmpty(regexp(text,'"DefiningRelation":\s*\[','once'));
        end
    end
end
