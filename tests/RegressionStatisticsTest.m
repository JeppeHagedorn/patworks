classdef RegressionStatisticsTest < matlab.unittest.TestCase
    %RegressionStatisticsTest - Verify model diagnostics and batch intervals
    methods (TestClassSetup)
        function addProject(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test,TestTags={'Unit','Native'})
        function knownOffsetAndSlopeForTwoResponses(testCase)
            y = [(1:4)',(2:5)'];
            p = [y(:,1)+2,3*y(:,2)-4];
            r = patworks.metrics.regressionStatistics(y,p,ResponseNames=["mass","strength"]);
            t = r.Summary;
            testCase.verifyEqual(t.Response,["mass";"strength"]);
            testCase.verifyEqual(t.Slope,[1;3],AbsTol=1e-12);
            testCase.verifyEqual(t.Intercept,[2;-4],AbsTol=1e-12);
            testCase.verifyEqual(t.Bias,[2;3]);
            testCase.verifyEqual(t.SEP(1),0);
            testCase.verifyEqual(t.Syx,[0;0],AbsTol=1e-12);
            testCase.verifyEqual(t.R2(1),1-16/5,AbsTol=1e-12);
            testCase.verifyEqual(t.RMSE.^2,t.Bias.^2+(t.N-1)./t.N.*t.SEP.^2,AbsTol=1e-12);
            testCase.verifyEmpty(r.Intervals);
        end

        function missingPairsAndDegenerateCohortsAreExplicit(testCase)
            y = [1 2;2 NaN;3 2;4 1;5 NaN];
            p = [2 3;NaN 7;4 5;6 1;6 NaN];
            cohorts = ["train";"train";"train";"test";"blank"];
            r = patworks.metrics.regressionStatistics(y,p,Cohorts=cohorts,Batches=[1;1;2;1;1]);
            t = r.Summary;
            train = t(t.Cohort=="train",:);
            testCase.verifyEqual(train.N,[2;2]);
            testCase.verifyEqual(train.MissingPairs,[1;1]);
            testCase.verifyEqual(train.NumBatches,[2;2]);
            testCase.verifyTrue(isnan(train.Slope(2)) && isnan(train.Intercept(2)) && isnan(train.R2(2)));
            testCase.verifyTrue(all(isnan(t.SEP(t.Cohort=="test"))));
            missing = t(t.Cohort=="blank" & t.Response=="Response 2",:);
            testCase.verifyEqual(missing.N,0);
            testCase.verifyTrue(all(isnan(missing{:,["RMSE","MAE","Bias","SEP","Syx","R2","Slope","Intercept","RPD","ReferenceSD"]})));
            testCase.verifyEqual(height(r.ByBatch),8);
        end

        function wholeBatchBootstrapMatchesHandResamplingAndPreservesRNG(testCase)
            y = (1:5)';
            p = y+[0;0;12;12;12];
            saved = rng;
            seed = 10;
            B = 99;
            r = patworks.metrics.regressionStatistics(y,p,Batches=["A";"A";"B";"B";"B"], ...
                NumBootstraps=B,Confidence=.80,Seed=seed);
            testCase.verifyEqual(rng,saved);
            testCase.verifyEqual(r.NumBootstraps,B);
            % Enumerate the three possible means of two resampled batches.
            local = RandStream('mt19937ar','Seed',seed);
            draws = randi(local,2,2,B);
            pickedB = sum(draws==2,1);
            possible = [0,36/5,12];
            sampled = sort(possible(1+pickedB));
            interval = r.Intervals(r.Intervals.Metric=="Bias",:);
            testCase.verifyEqual(interval.Estimate,36/5,AbsTol=1e-12);
            testCase.verifyEqual([interval.Lower interval.Upper], ...
                interp1(1:B,sampled,1+(B-1)*[.1 .9]),AbsTol=1e-12);
            testCase.verifyEqual(interval.ValidReplicates,B);
            testCase.verifyEqual(r.ByBatch.Bias,[0;12]);
            testCase.verifyEqual(r.ByBatch.N,[2;3]);
        end

        function oneContributingBatchCannotSupplyAnInterval(testCase)
            r = patworks.metrics.regressionStatistics([1;2;3;4],[0;3;NaN;NaN], ...
                Batches=[1;1;2;2],NumBootstraps=5);
            testCase.verifyEqual(r.Summary.NumBatches,1);
            testCase.verifyEqual(r.Intervals.ValidReplicates,zeros(9,1));
            testCase.verifyTrue(all(isnan(r.Intervals.Lower)));
        end

        function singularResamplesAreCountedPerStatistic(testCase)
            y = [0;0;1;1];
            r = patworks.metrics.regressionStatistics(y,2*y+1,Batches=[1;1;2;2], ...
                NumBootstraps=75,Seed=71);
            slope = r.Intervals(r.Intervals.Metric=="Slope",:);
            testCase.verifyGreaterThan(slope.ValidReplicates,2);
            testCase.verifyLessThan(slope.ValidReplicates,75);
            testCase.verifyEqual([slope.Estimate slope.Lower slope.Upper],[2 2 2],AbsTol=1e-12);
            testCase.verifyEqual(r.Intervals.ValidReplicates(r.Intervals.Metric=="Bias"),75);
        end

        function bootstrapRequiresBatchesAndMatchingRows(testCase)
            testCase.verifyError(@()patworks.metrics.regressionStatistics((1:4)',(1:4)',NumBootstraps=5), ...
                'patworks:metrics:ValidationBootstrap');
            testCase.verifyError(@()patworks.metrics.regressionStatistics((1:4)',(1:4)',Batches=["A","B"]), ...
                'patworks:metrics:ValidationLabels');
        end

        function inspectorUsesPredictionsFromEachRetainedCohort(testCase)
            X = [(1:10)',sin((1:10)')];
            y = [2*X(:,1)+X(:,2),3*X(:,1)-X(:,2)];
            model = patworks.regression.PLS(NumComponents=2).fit(X(1:6,:),y(1:6,:));
            viewer = patworks.inspector.PLSInspector(model,X(1:6,:),y(1:6,:), ...
                XTest=X(7:end,:),YTest=y(7:end,:));
            r = viewer.getValidationStatistics(ResponseNames=["A","B"], ...
                Batches=struct('train',[1;1;2;2;3;3],'test',[4;4;5;5]));
            testCase.verifyEqual(r.Predicted,[viewer.getPredictions('train');viewer.getPredictions('test')]);
            testCase.verifyEqual(r.Summary.Cohort,["train";"train";"test";"test"]);
            testCase.verifyEqual(r.Summary.N,[6;6;4;4]);
            testCase.verifyLessThan(max(r.Summary.RMSE),1e-10);
        end

        function plotReturnsOriginalRowIdentitiesAndConsistentBatchColors(testCase)
            r = patworks.metrics.regressionStatistics([1;2;NaN;4],[0;2;3;6], ...
                Cohorts=["holdout";"train";"train";"holdout"],Batches=["B";"A";"B";"A"],ResponseNames="mass");
            [fig,v] = patworks.plotting.plotRegressionResiduals(r,Response="mass",Visible="off");
            testCase.addTeardown(@close,fig);
            testCase.verifyEqual(v.OriginalRows,{[1;4];2});
            testCase.verifyEqual(v.Points(1).YData(:),[-1;2]);
            testCase.verifyEqual(v.Points(1).CData(:),[1;2]);
            testCase.verifyEqual(v.Points(2).CData,2);
            testCase.verifyEqual(v.BatchNames,["B";"A"]);
        end
    end
end
