classdef LearnMissingDataTest < matlab.unittest.TestCase
    %LearnMissingDataTest - Check the two gap exercises on calibration beers
    methods (TestClassSetup)
        function addSource(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test,TestTags={'Learn'})
        function gapsHaveEqualWidthAndMatchedValidationRows(testCase)
            r = runLesson("beerMissingBands");
            testCase.verifyEqual(r.Status,"passed");
            testCase.verifySize(r.HiddenWavelengths,[2 8]);
            testCase.verifyEqual(r.HiddenWavelengths(2,:),1250:10:1320);
            testCase.verifyEqual(numel(unique(r.HiddenWavelengths(1,:))),8);
            testCase.verifyEqual(r.Metrics.ValidationRows,10);
            [x,y] = beerGrid();
            train = mod((1:numel(y))',4) ~= 0;
            testCase.verifyEqual(r.Metrics.MeanRMSE, ...
                norm(y(~train)-mean(y(train)))/sqrt(nnz(~train)),AbsTol=1e-12);
            pls = fit(patworks.regression.PLS(NumComponents=3),x(train,:),y(train));
            z = x(~train,:);
            z(:,end-7:end) = NaN;
            expected = predict(pls,z,MissingX="pmp");
            testCase.verifyEqual(r.Comparison.Extract_PMP(2), ...
                norm(y(~train)-expected)/sqrt(nnz(~train)),AbsTol=1e-10);
            testCase.verifyTrue(all(isfinite(r.Comparison{:,2:end}),'all'));
        end

        function gappedErrorsFollowFromTheSameFits(testCase)
            % Recompute every gapped error of the lesson from its split.
            r = runLesson("beerMissingBands");
            [x,y] = beerGrid();
            train = mod((1:numel(y))',4) ~= 0;
            pc = fit(patworks.decomposition.PCA(NumComponents=3,StoreCovariance=true),x(train,:));
            pls = fit(patworks.regression.PLS(NumComponents=3,StoreCovariance=true),x(train,:),y(train));
            known = x(~train,:);
            p = size(x,2);
            hidden = {round(linspace(1,p,8)), p-7:p};
            routes = ["tsr","pmp"];
            for i = 1:2
                query = known;
                query(:,hidden{i}) = NaN;
                for j = 1:2
                    yhat = predict(pls,query,MissingX=routes(j));
                    testCase.verifyEqual(r.Comparison{i,1+j}, ...
                        norm(yhat-y(~train))/sqrt(nnz(~train)),AbsTol=1e-10);
                    rebuilt = inverseTransform(pc,transform(pc,query,MissingX=routes(j)));
                    residual = rebuilt(:,hidden{i})-known(:,hidden{i});
                    testCase.verifyEqual(r.Comparison{i,3+j}, ...
                        norm(residual,'fro')/sqrt(numel(residual)),AbsTol=1e-10);
                end
            end
            complete = norm(predict(pls,known)-y(~train))/sqrt(nnz(~train));
            testCase.verifyEqual(r.Metrics.CompleteRMSE,complete,AbsTol=1e-10);
            testCase.verifyEqual(r.Metrics.TrainingRMSE, ...
                norm(predict(pls,x(train,:))-y(train))/sqrt(nnz(train)),AbsTol=1e-10);
            testCase.verifyEqual(r.Relative{:,2:3},r.Comparison{:,2:3}/complete,AbsTol=1e-10);
        end

        function rotatedErrorPredictsEveryBeerOnce(testCase)
            % Each group of ten is predicted by a model fitted on the other 30.
            r = runLesson("beerMissingBands");
            [x,y] = beerGrid();
            group = mod((1:numel(y))',4);
            yhat = NaN(size(y));
            for g = 0:3
                out = group == g;
                model = fit(patworks.regression.PLS(NumComponents=3),x(~out,:),y(~out));
                yhat(out) = predict(model,x(out,:));
            end
            testCase.verifyTrue(all(isfinite(yhat)));
            testCase.verifyEqual(r.Metrics.RotatedRMSE, ...
                norm(yhat-y)/sqrt(numel(y)),AbsTol=1e-10);
        end

        function bandResultsMatchTheLessonText(testCase)
            % The numbers the lesson, docs/MISSING_DATA.md and the review
            % quote (degrees Plato), to their printed precision.
            r = runLesson("beerMissingBands");
            testCase.verifyEqual(r.Metrics.CompleteRMSE,0.19638,AbsTol=1e-5);
            % The ten validation beers are easier than the training beers.
            testCase.verifyEqual(r.Metrics.TrainingRMSE,0.58943,AbsTol=1e-5);
            testCase.verifyEqual(r.Metrics.RotatedRMSE,0.68878,AbsTol=1e-5);
            testCase.verifyLessThan(r.Metrics.CompleteRMSE,r.Metrics.TrainingRMSE);
            testCase.verifyEqual(r.Metrics.MeanRMSE,2.71864,AbsTol=1e-5);
            testCase.verifyEqual(r.Comparison.Extract_TSR,[0.22654;0.22642],AbsTol=1e-5);
            testCase.verifyEqual(r.Comparison.Extract_PMP,[0.24130;0.24141],AbsTol=1e-5);
            testCase.verifyEqual(r.Relative.TSR_vs_Complete,[1.1536;1.1530],AbsTol=1e-4);
            testCase.verifyEqual(r.Relative.PMP_vs_Complete,[1.2287;1.2293],AbsTol=1e-4);
        end

        function imputationResultsMatchTheLessonText(testCase)
            % PCA fills the hidden absorbances about 21 times better, yet
            % gives the larger pooled out-of-fold extract RMSE; both gapped
            % RMSECVs are at or below the complete-spectrum control.
            r = runLesson("beerImputationCheck");
            testCase.verifyEqual(r.Comparison.AbsorbanceRMSE(1:2),[0.038102;0.001850], ...
                RelTol=1e-3);
            testCase.verifyTrue(isnan(r.Comparison.AbsorbanceRMSE(3)));
            testCase.verifyEqual(r.Comparison.ExtractRMSECV,[0.89058;0.93078;0.93490],AbsTol=1e-5);
            testCase.verifyGreaterThan(r.Comparison.ExtractRMSECV(2), ...
                r.Comparison.ExtractRMSECV(1));
            testCase.verifyLessThanOrEqual(r.Comparison.ExtractRMSECV(1:2), ...
                r.Comparison.ExtractRMSECV(3));
            testCase.verifyGreaterThanOrEqual(r.Iterations,28);
            testCase.verifyLessThanOrEqual(r.Iterations,62);
            % no imputed absorbance outside twice the measured range
            testCase.verifyLessThan(r.ImputedRange(:,1),2*r.ImputedRange(:,2));
        end

        function predictedRowsUseOnlyTheirTrainingFits(testCase)
            % Recompute all three out-of-fold columns: training-mean fill,
            % PCA-EM fill of the training gaps, and complete spectra.
            r = runLesson("beerImputationCheck");
            [x,y] = beerGrid();
            complete = x;
            testCase.verifyEqual(r.Fold,mod((0:39)',5)+1);
            testCase.verifySize(r.OutOfFoldPredictions,[40 3]);
            testCase.verifyTrue(all(isfinite(r.OutOfFoldPredictions),'all'));
            testCase.verifyEqual(r.Comparison.ExtractRMSECV, ...
                vecnorm(r.OutOfFoldPredictions-y,2,1)'/sqrt(numel(y)),AbsTol=1e-12);
            [i,j] = ndgrid(1:size(x,1),1:size(x,2));
            x(mod(7*i+j,19)==0) = NaN;
            for k = 1:5
                test = r.Fold==k;
                gapped = x(~test,:);
                gaps = isnan(gapped);
                training = gapped;
                mu = repmat(mean(training,1,'omitnan'),size(training,1),1);
                training(gaps) = mu(gaps);
                expected = fit(patworks.regression.PLS(NumComponents=3, ...
                    StoreCovariance=true),training,y(~test));
                testCase.verifyEqual(r.OutOfFoldPredictions(test,1), ...
                    predict(expected,x(test,:),MissingX="tsr"),AbsTol=1e-10);
                testCase.verifyEqual(r.Metrics.TrainingGaps(k),nnz(gaps));
                pc = fit(patworks.decomposition.PCA(NumComponents=3,MissingX="em"),gapped);
                testCase.verifyTrue(pc.Converged);
                filled = gapped;
                filled(pc.MissingIndices) = pc.ImputedValues;
                testCase.verifyEqual(filled(~gaps),gapped(~gaps));
                expected = fit(patworks.regression.PLS(NumComponents=3, ...
                    StoreCovariance=true),filled,y(~test));
                testCase.verifyEqual(r.OutOfFoldPredictions(test,2), ...
                    predict(expected,x(test,:),MissingX="tsr"),AbsTol=1e-10);
                control = fit(patworks.regression.PLS(NumComponents=3),complete(~test,:),y(~test));
                testCase.verifyEqual(r.OutOfFoldPredictions(test,3), ...
                    predict(control,complete(test,:)),AbsTol=1e-10);
            end
        end
    end
end

function [x,y] = beerGrid()
    d = patworks.datasets.load("beer");
    cal = d.role("calibration");
    x = cal.X(:,ismember(cal.Axis,600:10:1320));
    y = cal.Y;
end

function result = runLesson(name)
    root = fileparts(fileparts(mfilename('fullpath')));
    run(fullfile(root,'examples','learn',name+".m"))
    result = learnResult;
end
