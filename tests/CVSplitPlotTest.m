classdef CVSplitPlotTest < matlab.unittest.TestCase
    %CVSplitPlotTest - Verify displayed memberships against submitted splits
    methods (TestClassSetup)
        function addProject(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test,TestTags={'Unit','Native','Plotting','ModelSelection'})
        function explicitRolesPreserveRowOrderAndUnusedSamples(testCase)
            s(1) = struct('TrainIndices',[1 4],'TestIndices',3);
            s(2) = struct('TrainIndices',[2 3],'TestIndices',[1 6]);
            groups = ["A" "A" "B" "B" "C" "C" "D"];
            ids = ["S7" "S4" "S9" "S3" "S2" "S1" "S8"];
            [fig,v] = patworks.plotting.plotCVSplits(s,7,Groups=groups, ...
                Labels=[2 2 1 1 1 2 2],SampleIDs=ids,Visible="off");
            testCase.addTeardown(@close,fig);
            expected = uint8([1 0 2 1 0 0 0;2 1 1 0 0 2 0]);
            testCase.verifyEqual(v.RoleCodes,expected);
            testCase.verifyEqual(findobj(v.AssignmentAxes,'Type','image').CData,expected);
            testCase.verifyEqual(v.TestCounts,[1;0;1;0;0;1;0]);
            testCase.verifyEqual(v.SplitSummary.SharedGroups,[1;1]);
            testCase.verifyEqual(v.SplitSummary.UnusedCount,[4;3]);
            testCase.verifyEqual(string(v.CoverageAxes.XTickLabel(:)),ids(:));
            testCase.verifyEqual(string(v.GroupAxes.YTickLabel),["A";"B";"C";"D"]);
        end

        function repeatedHoldoutsRetainFullCoverageWhenSubsetIsShown(testCase)
            s = patworks.modelSelection.makeSplits(20,Method="holdout",NumRepeats=5,Seed=19);
            counts = accumarray(vertcat(s.TestIndices),1,[20 1]);
            [fig,v] = patworks.plotting.plotCVSplits(s,20,SplitIndices=[5 2],Visible="off");
            testCase.addTeardown(@close,fig);
            testCase.verifyEqual(v.SplitIndices,[5 2]);
            testCase.verifyEqual(v.RoleCodes(1,s(5).TestIndices),uint8(2*ones(1,numel(s(5).TestIndices))));
            testCase.verifyEqual(v.TestCounts,counts);
            testCase.verifyEqual(v.SplitSummary.TestCount,repmat(4,5,1));
        end

        function savedGroupedRepeatsShowFoldIdentities(testCase)
            groups = repelem((1:6)',2);
            plans = patworks.modelSelection.makeSplits(12,Method="random",NumFolds=3, ...
                NumRepeats=2,Groups=groups,Seed=24);
            saved = struct('Splits',plans,'Groups',groups,'TestCounts',2*ones(12,1));
            [fig,v] = patworks.plotting.plotCVSplits(saved,SplitIndices=[3 4],Visible="off");
            testCase.addTeardown(@close,fig);
            testCase.verifyEqual(v.SplitSummary.Repeat,[1;1;1;2;2;2]);
            testCase.verifyEqual(v.SplitSummary.Fold,[1;2;3;1;2;3]);
            testCase.verifyEqual(v.SplitSummary.SharedGroups,zeros(6,1));
            testCase.verifyEqual(string(v.AssignmentAxes.YTickLabel(:)),["R1 / F3";"R2 / F1"]);
        end

        function nestedInnerUsesOriginalRowsAndShowsOuterTestAsUnused(testCase)
            s = struct('TrainIndices',{[3 5],[5 7]},'TestIndices',{7,3});
            nested = struct('TestCounts',ones(8,1),'InnerSplitsOriginal',{{s}}, ...
                'OuterSplits',struct('TrainIndices',[3 5 7],'TestIndices',[1 2]));
            [fig,v] = patworks.plotting.plotCVSplits(nested,InnerOf=1,Visible="off");
            testCase.addTeardown(@close,fig);
            testCase.verifyEqual(v.RoleCodes,uint8([0 0 1 0 1 0 2 0;0 0 2 0 1 0 1 0]));
            testCase.verifyEqual(v.TestCounts,[0;0;1;0;0;0;1;0]);
        end

        function timeSplitGapsAndUnusedTailAreVisible(testCase)
            s = patworks.modelSelection.makeSplits(13,Method="time",NumFolds=3, ...
                InitialTrainSize=3,Gap=1,TestSize=2);
            observed = struct('TestCounts',zeros(13,1),'Splits',s);
            [fig,v] = patworks.plotting.plotCVSplits(observed,Visible="off");
            testCase.addTeardown(@close,fig);
            testCase.verifyEqual(v.RoleCodes(1,:),uint8([1 1 1 0 2 2 0 0 0 0 0 0 0]));
            testCase.verifyEqual(v.TestCounts,[zeros(4,1);ones(6,1);zeros(3,1)]);
        end

        function legacyFoldIdsCanReconstructComplementMembership(testCase)
            legacy = struct('TestCounts',ones(4,1),'FoldIDs',[4;5;4;5]);
            [fig,v] = patworks.plotting.plotCVSplits(legacy,Visible="off");
            testCase.addTeardown(@close,fig);
            testCase.verifyEqual(v.RoleCodes,uint8([2 1 2 1;1 2 1 2]));
        end

        function incompleteLegacyEvidenceRequiresOriginalSplits(testCase)
            legacy = struct('TestCounts',ones(6,1),'IsPartition',true, ...
                'FoldIDs',[],'TrainIndices',{{}},'TestIndices',{{[1;3;5],[2;4;6]}});
            testCase.verifyError(@()patworks.plotting.plotCVSplits(legacy,Visible="off"), ...
                'patworks:plotting:CVUnstoredSplits');
        end

        function largePlanShowsOriginalSplitNumbersAtBothEnds(testCase)
            n = 113;
            s = arrayfun(@(j)struct('TrainIndices',setdiff(1:n,j),'TestIndices',j),1:n);
            [fig,v] = patworks.plotting.plotCVSplits(s,n,Visible="off");
            testCase.addTeardown(@close,fig);
            testCase.verifySize(v.RoleCodes,[80 n]);
            testCase.verifyEqual(v.SplitIndices([1 end]),[1 n]);
            testCase.verifyEqual(v.TestCounts,ones(n,1));
            testCase.verifyEqual(sum(v.RoleCodes==2,2),ones(80,1));
        end
    end
end
