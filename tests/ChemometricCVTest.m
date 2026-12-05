classdef ChemometricCVTest < matlab.unittest.TestCase
    %ChemometricCVTest - Check split geometry, fold identities and pooled scoring
    methods (TestClassSetup)
        function source(tc)
            tc.applyFixture(matlab.unittest.fixtures.PathFixture(fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function contiguousBalancesRemainderInAcquisitionOrder(tc)
            s = patworks.modelSelection.makeSplits(10,Method="contiguous",NumFolds=3);
            tc.verifyEqual({s.TestIndices},{(1:4)',(5:7)',(8:10)'});
            tc.verifyEqual(s(2).TrainIndices,[1:4 8:10]');
        end
        function venetianBlindsHonorBlocksAndRemainder(tc)
            s = patworks.modelSelection.makeSplits(15,Method="venetian",NumFolds=3,BlockSize=2);
            tc.verifyEqual({s.TestIndices},{[1 2 7 8 13 14]',[3 4 9 10 15]',[5 6 11 12]'});
        end
        function predefinedClassesCanBeStrataOrIndivisibleUnits(tc)
            labels = ["A","B","A","B","A","B","A","B"];
            s = patworks.modelSelection.makeSplits(8,Method="venetian",Labels=labels,NumFolds=2);
            tc.verifyEqual(s(1).TestIndices,[1 2 5 6]');
            p = patworks.modelSelection.makeSplits(8,Method="predefined",FoldIDs=labels);
            tc.verifyEqual(p(1).TestIndices,[1 3 5 7]');
            g = patworks.modelSelection.makeSplits(8,Method="loo",Groups=categorical(labels));
            tc.verifyEqual(g,p);
        end
        function groupsStayIntactWithinStratifiedBlinds(tc)
            groups = [1:8 1:8];
            labels = repmat([1 1 1 1 2 2 2 2],1,2);
            s = patworks.modelSelection.makeSplits(16,Method="venetian",Groups=groups,Labels=labels,NumFolds=2);
            tc.verifyEqual(s(2).TestIndices,[2 4 6 8 10 12 14 16]');
            tc.verifyEmpty(intersect(groups(s(2).TestIndices),groups(s(2).TrainIndices)));
        end
        function partialAssignmentRepairsEmptyFoldWithoutMovingLocks(tc)
            s = patworks.modelSelection.makeSplits(6,Method="venetian",NumFolds=3,FoldIDs=[0 1 0 0 1 0]);
            tc.verifyTrue(all(ismember([2 5],s(1).TestIndices)));
            tc.verifyNotEmpty(s(2).TestIndices);
            tc.verifyEqual(sort(vertcat(s.TestIndices)),(1:6)');
        end
        function fixedReplicatePropagatesAndConflictingLocksRaise(tc)
            groups = repelem((1:4)',2);
            s = patworks.modelSelection.makeSplits(8,Method="random",Groups=groups,NumFolds=2,FoldIDs=[2 zeros(1,7)]);
            tc.verifyTrue(all(ismember([1 2],s(2).TestIndices)));
            tc.verifyError(@() patworks.modelSelection.makeSplits(8,Method="random",Groups=groups, ...
                NumFolds=2,FoldIDs=[2 1 zeros(1,6)]),'patworks:modelSelection:ConflictingFolds');
            tc.verifyError(@() patworks.modelSelection.makeSplits(4,Method="venetian", ...
                NumFolds=2,FoldIDs=ones(1,4)),'patworks:modelSelection:ConflictingFolds');
        end
        function pooledLOOR2AndGridSearchUseAllPredictions(tc)
            x = (1:8)'; y = 3*x+2;
            s = patworks.modelSelection.makeSplits(8,Method="loo");
            factory = @(p) patworks.regression.PLS(NumComponents=p.A);
            cv = patworks.modelSelection.crossValidate(factory(struct('A',1)),x,y,Splits=s, ...
                Scoring="r2",Aggregation="pooled",NJobs=1);
            tc.verifyTrue(all(isnan(cv.FoldScores)));
            tc.verifyEqual(cv.Score,1,AbsTol=1e-12);
            tc.verifyEqual(cv.PooledPredictions,y,AbsTol=1e-10);
            grid = patworks.modelSelection.gridSearch(factory,struct('A',1),x,y,Splits=s, ...
                Scoring="r2",Aggregation="pooled",NJobs=1);
            tc.verifyTrue(isnan(grid.Results.MeanScore));
            tc.verifyEqual(grid.BestScore,cv.Score);
        end
        function nestedInnerPlanSlicesClassLabelsAndKeepsGroupsLocal(tc)
            x=(1:24)'; y=x.^2;
            groups=repelem((1:12)',2);
            labels=repelem(["A";"B"],12);
            outer=patworks.modelSelection.makeSplits(24,Method="venetian",Groups=groups,NumFolds=3);
            design=struct('Method',"venetian",'NumFolds',2,'Labels',labels);
            r=patworks.modelSelection.nestedValidate(@fitOne,x,y,OuterSplits=outer(2), ...
                Groups=groups,InnerDesign=design,NJobs=1);
            train=outer(2).TrainIndices;
            expected=patworks.modelSelection.makeSplits(numel(train),Method="venetian", ...
                NumFolds=2,Groups=groups(train),Labels=labels(train));
            tc.verifyEqual(r.InnerSplitsLocal{1},expected);
            tc.verifyEqual(r.InnerSplitsOriginal{1}(2).TestIndices,train(expected(2).TestIndices));
            tc.verifyEmpty(intersect(r.InnerSplitsOriginal{1}(2).TestIndices,outer(2).TestIndices));
        end
        function impossibleBlindWidthAndIdenticalRepeatsRaise(tc)
            tc.verifyError(@() patworks.modelSelection.makeSplits(6,Method="venetian", ...
                NumFolds=3,BlockSize=4),'patworks:modelSelection:InvalidSplitSettings');
            tc.verifyError(@() patworks.modelSelection.makeSplits(6,Method="loo",Repeats=2), ...
                'patworks:modelSelection:InvalidSplitSettings');
        end

        function repeatedPlansCarryRepeatAndFoldIdentities(tc)
            s=patworks.modelSelection.makeSplits(8,Method="random",NumFolds=2,Repeats=3);
            tc.verifyEqual([s.Repeat],[1 1 2 2 3 3]);
            tc.verifyEqual([s.Fold],[1 2 1 2 1 2]);
        end

        function groupLeakageRejectedEvenForExplicitPlans(tc)
            x=(1:8)'; g=repelem((1:4)',2);
            s=patworks.modelSelection.makeSplits(8,Method="venetian",NumFolds=2);
            model=patworks.regression.PLS(NumComponents=1);
            tc.verifyError(@()patworks.modelSelection.crossValidate(model,x,x, ...
                Splits=s,Groups=g,Scoring="rmse"),'patworks:modelSelection:GroupLeakage');
        end

        function pooledComponentPathAgreesWithIndividualFits(tc)
            x=(1:12)'; X=[x sin(x)]; y=x+sin(x)/2;
            s=patworks.modelSelection.makeSplits(12,Method="loo");
            path=patworks.modelSelection.plsPathSearch(@(~)[],struct('ID',1),[1 2], ...
                X,y,Splits=s,Scoring="r2",Aggregation="pooled",NJobs=1);
            tc.verifyTrue(all(isnan(path.Results.MeanScore)));
            tc.verifyEqual(path.BestCV.PooledTruth,y);
            tc.verifyEqual(path.BestScore,1,AbsTol=1e-11);
            tc.verifyEqual(path.BestNumComponents,2);
        end

        function directTextFoldIDsUseFirstAppearanceAcrossEvaluators(tc)
            x=(1:12)'; folds=repmat({'west';'east';'north'},4,1);
            model=patworks.regression.PLS(NumComponents=1);
            cv=patworks.modelSelection.crossValidate(model,x,2*x,FoldIDs=folds,Scoring="rmse",NJobs=1);
            path=patworks.modelSelection.plsPathSearch(@(~)[],struct('ID',1),1,x,2*x, ...
                FoldIDs=categorical(folds),NJobs=1);
            tc.verifyEqual(cv.FoldValues,["west";"east";"north"]);
            tc.verifyEqual(path.BestCV.Splits,cv.Splits);
            tc.verifyEqual(cv.Splits(1).TestIndices,[1;4;7;10]);
        end

        function innerTimePreservesChronologyWithReorderedOuterRowsAndGroups(tc)
            x=(1:20)'; groups=repelem((1:10)',2);
            outer=struct('TrainIndices',[9:16 1:8]','TestIndices',(17:20)');
            inner=struct('Method',"time",'InitialTrainSize',6,'TestSize',4,'Gap',2,'NumFolds',2);
            result=patworks.modelSelection.nestedValidate(@fitOne,x,x.^2,OuterSplits=outer, ...
                Groups=groups,InnerDesign=inner,NJobs=1);
            first=result.InnerSplitsOriginal{1}(1);
            tc.verifyEqual(first.TrainIndices,(1:6)');
            tc.verifyEqual(first.TestIndices,(9:12)');
        end
    end
end

function search = fitOne(X,y,~,~)
    model=patworks.regression.PLS(NumComponents=1);
    search=struct('BestEstimator',model.fit(X,y),'BestParameters',struct('Components',1));
end
