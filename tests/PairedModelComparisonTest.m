classdef PairedModelComparisonTest < matlab.unittest.TestCase
    %PairedModelComparisonTest - Check matched validation and external predictions
    methods (TestClassSetup)
        function source(t)
            root = fileparts(fileparts(mfilename('fullpath')));
            t.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test,TestTags={'Unit','Native','Validation'})
        function externalDataMatchByScanAndUseBothPredictions(t)
            [a,b] = externalData;
            r = patworks.metrics.pairedModelComparison(a,b([3 4 1 2],:), ...
                ModelNames=["ordinary","robust"],ResponseNames=["strength","moisture"]);
            s = r.Summary;
            t.verifyEqual(s.Response,["strength";"moisture"]);
            t.verifyEqual(s.Pairs,[3;1]);
            t.verifyEqual(s.UniqueSamples,[4;4]);
            t.verifyEqual(s.MissingPairs,[0;2]);
            t.verifyEqual(s.ZeroWeightPairs,[1;1]);
            t.verifyEqual(s.WeightSum,[4;2]);
            t.verifyEqual(s.RMSE_A,[sqrt(3);1],AbsTol=1e-12);
            t.verifyEqual(s.RMSE_B,[sqrt(1.75);2],AbsTol=1e-12);
            t.verifyEqual(s.DeltaMAE,[-.25;1],AbsTol=1e-12);
            t.verifyEqual(s.DeltaBias,[-.25;-3],AbsTol=1e-12);
            t.verifyEqual(r.Coverage.OriginalRowB,[3;4;1;2]);
            t.verifyEqual(r.ByBatch.Pairs,[2;1;1;0]);
            t.verifyEqual(r.BySpecimen.SpecimenID,["u";"v";"w";"u";"v";"w"]);
            t.verifyTrue(isnan(r.BySpecimen.DeltaRMSE(6)));
            t.verifyEmpty(r.Intervals);
            single=patworks.metrics.pairedModelComparison(a(2,:),b(2,:));
            t.verifyEqual(single.Summary.DeltaMAE,[-1;1]);
        end

        function matchingRepeatAndPartialCoveragePreservesMembership(t)
            [a,b,ta,tb] = repeatedData;
            r = patworks.metrics.pairedModelComparison(a,b,SampleInfo=ta,CandidateSampleInfo=tb);
            t.verifyEqual(r.Coverage.TestAppearances,[0;1;2;0;0;1]);
            t.verifyEqual(r.Appearances.OriginalRowA,[2;3;6;3]);
            t.verifyEqual(r.Appearances.OriginalRowB,[4;5;2;5]);
            t.verifyEqual(r.Appearances.Split,[1;1;1;2]);
            t.verifyEqual(r.Appearances.CandidateSplit,[2;2;2;1]);
            t.verifyEqual(r.Appearances.PredictionB,[3;4;7;8]);
            t.verifyEqual(r.Summary.Pairs,4);
            t.verifyEqual(r.Summary.UniqueSamples,3);
            t.verifyEqual(r.Summary.RMSE_B,sqrt((1+1+1+25)/4),AbsTol=1e-12);
        end

        function retainedMembershipAndReferenceConflictsAreRejected(t)
            [a,b,ta,tb] = repeatedData;
            clash = b; clash.OuterSplits(2).TrainIndices = 1;
            t.verifyError(@()patworks.metrics.pairedModelComparison(a,clash,SampleInfo=ta, ...
                CandidateSampleInfo=tb),'patworks:metrics:PairSplits');
            gap = b; gap.OuterSplits(1).GapIndices = 2;
            t.verifyError(@()patworks.metrics.pairedModelComparison(a,gap,SampleInfo=ta, ...
                CandidateSampleInfo=tb),'patworks:metrics:PairSplits');
            bad = b; bad.PooledTruth(1)=100;
            t.verifyError(@()patworks.metrics.pairedModelComparison(a,bad,SampleInfo=ta, ...
                CandidateSampleInfo=tb),'patworks:metrics:PairAlignment');
            misordered=a; misordered.PooledSampleIndices=flip(misordered.PooledSampleIndices);
            t.verifyError(@()patworks.metrics.pairedModelComparison(misordered,a), ...
                'patworks:metrics:PairAlignment');
            stale=a; stale.TestIndices={flip(a.Splits(1).TestIndices),a.Splits(2).TestIndices};
            t.verifyError(@()patworks.metrics.pairedModelComparison(stale,a),'patworks:metrics:PairAlignment');
        end

        function duplicateIdentitiesAndInconsistentMetadataAreRejected(t)
            [a,b]=externalData;
            ids=b; ids.SampleID(2)=ids.SampleID(1);
            t.verifyError(@()patworks.metrics.pairedModelComparison(a,ids),'patworks:metrics:PairIdentity');
            ids=b; ids.SampleID(2)="different";
            t.verifyError(@()patworks.metrics.pairedModelComparison(a,ids),'patworks:metrics:PairIdentity');
            ids=b; ids.SpecimenID(1)="different";
            t.verifyError(@()patworks.metrics.pairedModelComparison(a,ids),'patworks:metrics:PairIdentity');
            weights=b; weights.Weight(1)=3;
            t.verifyError(@()patworks.metrics.pairedModelComparison(a,weights),'patworks:metrics:PairAlignment');
            names=removevars(b,'Batch');
            t.verifyError(@()patworks.metrics.pairedModelComparison(a,names),'patworks:metrics:PairIdentity');
        end

        function completeCaseWithNoCommonValuesKeepsUndefinedRow(t)
            [a,b]=externalData;
            b.Predicted(:,2) = NaN;
            r=patworks.metrics.pairedModelComparison(a,b, ...
                NumBootstraps=31,BootstrapUnit="batch",Seed=11);
            t.verifyEqual(r.Summary.Pairs(2),0);
            t.verifyTrue(isnan(r.Summary.DeltaRMSE(2)));
            t.verifyEqual(r.Intervals.ValidReplicates([2 4 6]),[0;0;0]);
            t.verifyTrue(all(isnan(r.Intervals.Lower([2 4 6]))));
            t.verifyTrue(all(isnan(r.Intervals.Upper([2 4 6]))));
        end

        function bootstrapDrawsWholeUnitsAndIsPaired(t)
            ids=["s1";"s2";"s3"];
            batches=["large";"large";"small"];
            a=table(ids,batches,zeros(3,1),[1;1;5], ...
                'VariableNames',{'SampleID','Batch','Observed','Predicted'});
            b=a; b.Predicted=[0;0;1];
            before=rng;
            r=patworks.metrics.pairedModelComparison(a,b, ...
                NumBootstraps=200,BootstrapUnit="batch",Confidence=.9,Seed=51);
            t.verifyEqual(rng,before);
            t.verifyEqual(r.NumBootstraps,200);
            delta=r.Intervals(r.Intervals.Metric=="DeltaRMSE",:);
            t.verifyEqual(delta.Clusters,2);
            t.verifyEqual(delta.ValidReplicates,200);
            t.verifyEqual(delta.Estimate,sqrt(1/3)-3,AbsTol=1e-12);
            t.verifyEqual([delta.Lower delta.Upper],[-4 -1],AbsTol=1e-12);
            swapped=patworks.metrics.pairedModelComparison(b([3 2 1],:),a, ...
                NumBootstraps=200,BootstrapUnit="batch",Confidence=.9,Seed=51);
            t.verifyEqual(swapped.Intervals.Lower,-r.Intervals.Upper,AbsTol=1e-12);
            t.verifyEqual(swapped.Intervals.Upper,-r.Intervals.Lower,AbsTol=1e-12);
        end

        function requiresDeclaredIndependentUnits(t)
            [a,b]=externalData;
            t.verifyError(@()patworks.metrics.pairedModelComparison(a,b,NumBootstraps=20), ...
                'patworks:metrics:PairBootstrap');
            a.Batch(:)="only"; b.Batch(:)="only";
            t.verifyError(@()patworks.metrics.pairedModelComparison(a,b,NumBootstraps=20, ...
                BootstrapUnit="batch"),'patworks:metrics:PairBootstrap');
        end

        function currentCVAndNestedRunHaveTheSameOuterAppearances(t)
            x=(1:16)'; X=[x cos(x) sin(x/2)]; y=x+cos(x);
            splits=patworks.modelSelection.makeSplits(16,Method="venetian",NumFolds=4);
            ordinary=patworks.modelSelection.crossValidate( ...
                patworks.regression.PLS(NumComponents=1),X,y,Splits=splits,Scoring="rmse",NJobs=1);
            nested=patworks.modelSelection.nestedValidate(@fixedSearch,X,y, ...
                OuterSplits=splits,NumInnerFolds=2,Scoring="rmse",NJobs=1);
            comparison=patworks.metrics.pairedModelComparison(ordinary,nested);
            t.verifyEqual(comparison.Summary.DeltaRMSE,0,AbsTol=1e-12);
            t.verifyEqual(comparison.Coverage.TestAppearances,ones(16,1));
            t.verifyEqual(comparison.Identity,"original row indices");
            ordinary.OutOfFoldPredictions(1)=ordinary.OutOfFoldPredictions(1)+1;
            t.verifyError(@()patworks.metrics.pairedModelComparison(ordinary,nested),'patworks:metrics:PairAlignment');
        end

        function explicitRepeatIDsDisambiguateIdenticalFolds(t)
            s=struct('TrainIndices',{[1;2],[1;2]},'TestIndices',{[3;4],[3;4]}, ...
                'Repeat',{1,2},'Fold',{1,1});
            a=fakeCV(s,4,[5;1;2;6]);
            b=fakeCV(flip(s),4,[2;6;5;1]);
            r=patworks.metrics.pairedModelComparison(a,b);
            t.verifyEqual(r.Appearances.CandidateSplit,[2;2;1;1]);
            t.verifyEqual(r.Appearances.Repeat,[1;1;2;2]);
            t.verifyEqual(r.Appearances.PredictionA,r.Appearances.PredictionB);
            a.Splits=rmfield(a.Splits,{'Repeat','Fold'});
            t.verifyError(@()patworks.metrics.pairedModelComparison(a,a),'patworks:metrics:PairSplits');
        end
    end
end

function [a,b]=externalData
    a=table(["s1";"s2";"s3";"s4"],["u";"u";"v";"w"],["I";"I";"II";"II"], ...
        zeros(4,2),[2 NaN;2 1;0 3;11 7],[1;2;1;0], ...
        'VariableNames',{'SampleID','SpecimenID','Batch','Observed','Predicted','Weight'});
    b=a; b.Predicted=[1 1;1 -2;2 NaN;8 7];
end

function [a,b,ta,tb]=repeatedData
    s=struct('TrainIndices',{[1;4],1},'TestIndices',{[2;3;6],3},'GapIndices',{5,4});
    a=fakeCV(s,6,[4;4;8;5]);
    ta=table("scan"+(1:6)',[1;1;2;2;3;3],'VariableNames',{'SampleID','SpecimenID'});
    % B's input scan order is 4,6,1,2,3,5. B also stores the folds in
    % reverse order and permutes the first chronological test set.
    tb=ta([4 6 1 2 3 5],:);
    sB=struct('TrainIndices',{3,[1;3]},'TestIndices',{5,[2;5;4]},'GapIndices',{1,6});
    b=fakeCV(sB,6,[8;7;4;3]);
    b.PooledTruth=[3;6;3;2];
    b.OuterSplits=b.Splits;
    b=rmfield(b,'Splits');
end

function cv=fakeCV(s,n,p)
    rows=vertcat(s.TestIndices);
    cv=struct('Splits',s,'TestCounts',accumarray(rows,1,[n 1]),'PooledSampleIndices',rows, ...
        'PooledTruth',rows,'PooledPredictions',p,'Scoring',"rmse");
end

function run=fixedSearch(X,y,~,~)
    model=patworks.regression.PLS(NumComponents=1);
    run=struct('BestEstimator',model.fit(X,y));
end
