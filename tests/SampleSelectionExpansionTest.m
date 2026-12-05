classdef SampleSelectionExpansionTest < matlab.unittest.TestCase
    %SampleSelectionExpansionTest - Check designed calibration partitions
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function selectsHandSolvableCoverage(testCase)
            [rows,info] = patworks.modelSelection.selectSamples([0;1;4;8;13;20],3);
            testCase.verifyEqual(rows,[1;4;6]);
            testCase.verifyEqual(info.SelectionOrder,[1;6;4]);
            testCase.verifyEqual(info.TestIndices,[2;3;5]);
            testCase.verifyEqual(info.Mask,[true;false;false;true;false;true]);
        end
        function zeroAndAllHaveExplicitResults(testCase)
            none = patworks.modelSelection.selectSamples((1:5).',0);
            allRows = patworks.modelSelection.selectSamples((1:5).',5);
            testCase.verifyEqual(none,zeros(0,1));
            testCase.verifyEqual(allRows,(1:5).');
        end
        function singleChoosesFarthestFromCentroid(testCase)
            rows = patworks.modelSelection.selectSamples([0;1;4;8;13;20],1);
            testCase.verifyEqual(rows,6);
        end
        function duplicateTiesUseOriginalRowOrder(testCase)
            [rows,info] = patworks.modelSelection.selectSamples(ones(5,3),3);
            testCase.verifyEqual(rows,[1;2;3]);
            testCase.verifyEqual(info.SelectionOrder,[1;2;3]);
        end
        function sourceRowsSurviveSelectionAndExclusions(testCase)
            [rows,info] = patworks.modelSelection.selectSamples( ...
                [0;1;4;8;13;20],2,IncludedRows=[2 4 6]);
            testCase.verifyEqual(rows,[2;6]);
            testCase.verifyEqual(info.TestIndices,4);
            testCase.verifyEqual(info.ExcludedIndices,[1;3;5]);
        end
        function groupsAreSelectedAsIndivisibleCentroids(testCase)
            [rows,info] = patworks.modelSelection.selectSamples( ...
                [0;.2;4;4.2;10;10.2],2,Groups=[1;1;2;2;3;3]);
            testCase.verifyEqual(rows,[1;2;5;6]);
            testCase.verifyEqual(info.TestIndices,[3;4]);
            testCase.verifyEqual(info.NumSelectedUnits,2);
        end
        function partialGroupsCannotLeakAcrossIncludedRows(testCase)
            testCase.verifyError(@() patworks.modelSelection.selectSamples( ...
                (1:6).',1,Groups=[1;1;2;2;3;3],IncludedRows=[1 3 4 5 6]), ...
                'patworks:modelSelection:PartialSelectionGroup');
        end
        function duplexPartitionsCoverWithoutOverlap(testCase)
            [rows,info] = patworks.modelSelection.selectSamples( ...
                [0;1;4;8;13;20],3,Method="duplex");
            testCase.verifyEqual(numel(rows),3);
            testCase.verifyEmpty(intersect(rows,info.TestIndices));
            testCase.verifyEqual(sort([rows;info.TestIndices]),(1:6).');
            testCase.verifyEqual(rows,[1;4;6]);
        end
        function rigidCoordinateChangesPreserveCoverage(testCase)
            X = [0 0;1 2;4 1;8 0;13 3;20 0];
            first = patworks.modelSelection.selectSamples(X,4);
            second = patworks.modelSelection.selectSamples(X*[0 -1;1 0]+[4 -8],4);
            testCase.verifyEqual(second,first);
        end
        function explicitScalingUsesCalibrationColumnStatistics(testCase)
            X = [0 0;1 200;4 100;8 0;13 300;20 0];
            actual = patworks.modelSelection.selectSamples(X,4,Scale=true);
            expected = patworks.modelSelection.selectSamples((X-mean(X,1))./std(X,0,1),4);
            testCase.verifyEqual(actual,expected);
        end
        function doesNotConsumeCallerRandomness(testCase)
            stream = RandStream.getGlobalStream();
            before = stream.State;
            patworks.modelSelection.selectSamples((1:9).',4);
            testCase.verifySameHandle(RandStream.getGlobalStream(),stream);
            testCase.verifyEqual(stream.State,before);
        end
        function rejectsImpossibleAndDuplicateRequests(testCase)
            testCase.verifyError(@() patworks.modelSelection.selectSamples((1:3).',4), ...
                'patworks:modelSelection:SelectionCount');
            testCase.verifyError(@() patworks.modelSelection.selectSamples( ...
                (1:3).',1,IncludedRows=[1 1 2]), ...
                'patworks:modelSelection:SelectionRows');
        end
    end
end
