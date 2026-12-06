classdef IntervalImputedAggregationTest < matlab.unittest.TestCase
    %IntervalImputedAggregationTest - Verify specimen boundaries and pooled scoring
    methods (TestClassSetup)
        function addProject(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function imputedLooMatchesManualWeightedPredictions(testCase)
            [X,y] = data();
            X([2 8],2) = NaN;
            n = numel(y);
            ids = "sample-" + string(1:n);
            model = patworks.regression.PLS(NumComponents=1);
            weights = (0:n-1).';
            result = patworks.modelSelection.imputedCrossValidate(model,X,y.', ...
                FoldIDs=ids,Groups=ids,Scoring="r2",Aggregation="pooled", ...
                SampleWeights=weights.',ReturnModels=true,NJobs=1);
            prediction = zeros(n,1);
            for k=1:n
                train = (1:n)~=k;
                imputer = fit(patworks.preprocessing.FittedImputer(),X(train,:));
                fitted = model.fit(imputer.transform(X(train,:)),y(train));
                prediction(k) = fitted.predict(imputer.transform(X(k,:)));
                testCase.verifyEqual(result.FittedImputers{k}.Statistics,imputer.Statistics);
            end
            center = sum(weights.*y)/sum(weights);
            expected = 1-sum(weights.*(prediction-y).^2)/sum(weights.*(y-center).^2);
            testCase.verifyEqual(result.PooledPredictions,prediction,AbsTol=1e-12);
            testCase.verifyEqual(result.Score,expected,AbsTol=1e-12);
            testCase.verifyEqual(result.PooledScore,result.Score);
            testCase.verifyEqual(result.FoldValues,ids.');
            testCase.verifyEqual(result.Groups,ids.');
            testCase.verifyTrue(isnan(result.MeanScore) && all(isnan(result.FoldScores)));
        end

        function repeatedCoverageCountsEachAppearanceInPooledCallback(testCase)
            [X,y] = data();
            X(2,1) = NaN;
            splits = struct('TrainIndices',{(6:12).',(7:12).'}, ...
                'TestIndices',{[1;3;4], [3;4;5;6]});
            weights = (1:12).';
            scorer = @(truth,pred,w) sqrt(sum(w.*(pred-truth).^2)/sum(w));
            model = patworks.regression.PLS(NumComponents=1);
            result = patworks.modelSelection.imputedCrossValidate(model,X,y, ...
                Splits=splits,Scoring=scorer,SampleWeights=weights, ...
                Aggregation="pooled",ReturnIndices=false,NJobs=1);
            appearances = [1;3;4;3;4;5;6];
            testCase.verifyEqual(result.PooledSampleIndices,appearances);
            testCase.verifyEqual(result.Score,scorer(y(appearances), ...
                vertcat(result.SplitPredictions{:}),weights(appearances)),AbsTol=1e-12);
            testCase.verifyEmpty(result.OutOfFoldPredictions);
            testCase.verifyEmpty(result.TrainIndices);
            testCase.verifyEqual(result.TestIndices,{[1;3;4];[3;4;5;6]});
        end

        function plainAndImputedFoldScorersShareZeroWeightSemantics(testCase)
            [X,y] = data();
            model = patworks.regression.PLS(NumComponents=1);
            ids = repelem((1:3).',4);
            weights = double(ids~=1);
            for evaluate = {@patworks.modelSelection.crossValidate,@patworks.modelSelection.imputedCrossValidate}
                evaluator = evaluate{1};
                result = evaluator(model,X,y,FoldIDs=ids,Scoring="rmse", ...
                    SampleWeights=weights,Aggregation="pooled",NJobs=1);
                expected = sqrt(mean((y(ids~=1)-result.OutOfFoldPredictions(ids~=1)).^2));
                testCase.verifyEqual(result.Score,expected,AbsTol=1e-12);
                testCase.verifyTrue(isnan(result.FoldScores(1)));
                % Mean-fold scoring still rejects a fold with zero total weight
                % (pooled, the default, scores over the weighted rows instead).
                testCase.verifyError(@() evaluator(model,X,y,FoldIDs=ids,Scoring="rmse", ...
                    SampleWeights=weights,Aggregation="mean-fold",NJobs=1),'patworks:modelSelection:InvalidWeights');
            end
        end

        function looRanksSingleAndMultipleIntervalsByPooledR2(testCase)
            [X,y] = data();
            ids = (1:numel(y)).';
            single = patworks.modelSelection.intervalPLSSearch(X,y,Width=1,Components=1, ...
                FoldIDs=ids,Groups=ids,Scoring="r2",Aggregation="pooled",NJobs=1);
            multi = patworks.modelSelection.multiIntervalPLSSearch(X,y,Width=1,Components=1:2, ...
                FoldIDs=ids,Groups=ids,Scoring="r2",Aggregation="pooled", ...
                Strategy="exhaustive",MaxIntervals=2,NJobs=1);
            testCase.verifyEqual(single.BestScore,max(single.Results.PooledScore),AbsTol=1e-12);
            testCase.verifyTrue(all(isnan(single.Results.MeanScore)));
            testCase.verifyEqual(multi.BestScore,multi.BestCV.PooledScore,AbsTol=1e-12);
            testCase.verifyEqual(multi.BestScore,max(multi.Results.PooledScore,[],'omitnan'),AbsTol=1e-12);
            testCase.verifyEqual(multi.SelectedIndices,[1;3]);
            testCase.verifyEqual(multi.BestScore,1,AbsTol=1e-12);
            for k=1:numel(multi.SubsetResults)
                rows = multi.Results.SubsetIndex==k & multi.Results.Status=="passed";
                testCase.verifyEqual(multi.SubsetResults(k).BestScore,max(multi.Results.PooledScore(rows)),AbsTol=1e-12);
            end
        end

        function allEntryPointsRejectSpecimenLeakageAndAcceptTextFolds(testCase)
            [X,y] = data();
            groups = repelem(["A";"B";"C"],4);
            bad = repmat(["one";"two"],6,1);
            model = patworks.regression.PLS(NumComponents=1);
            calls = {@(folds) patworks.modelSelection.intervalPLSSearch(X,y,Width=2, ...
                         Components=1,FoldIDs=folds,Groups=groups,NJobs=1), ...
                     @(folds) patworks.modelSelection.multiIntervalPLSSearch(X,y,Width=2, ...
                         Components=1,FoldIDs=folds,Groups=groups,NJobs=1), ...
                     @(folds) patworks.modelSelection.imputedCrossValidate(model,X,y, ...
                         FoldIDs=folds,Groups=groups,NJobs=1)};
            for k=1:numel(calls)
                evaluate = calls{k};
                testCase.verifyError(@() evaluate(bad),'patworks:modelSelection:GroupLeakage');
                result = evaluate(groups);
                testCase.verifyEqual(result.Aggregation,"pooled");
                if isfield(result,'BestCV'), cv = result.BestCV; else, cv = result; end
                testCase.verifyEqual(cv.Groups,groups);
                testCase.verifyEqual(cv.Score,cv.PooledScore,AbsTol=1e-12);
                residual = cv.PooledPredictions-cv.PooledTruth;
                testCase.verifyEqual(cv.Score,sqrt(mean(residual.^2)),AbsTol=1e-12);
            end
        end
    end
end

function [X,y] = data()
    t = (1:12).';
    X = [t,cos(2*t),sin(t),mod(t,3)];
    y = t+2*sin(t);
end
