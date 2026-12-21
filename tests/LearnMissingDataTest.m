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

        function bandResultsMatchTheLessonText(testCase)
            % The numbers the lesson, docs/MISSING_DATA.md and the review
            % quote (degrees Plato), to their printed precision.
            r = runLesson("beerMissingBands");
            testCase.verifyEqual(r.Metrics.CompleteRMSE,0.19638,AbsTol=1e-5);
            testCase.verifyEqual(r.Metrics.MeanRMSE,2.71864,AbsTol=1e-5);
            testCase.verifyEqual(r.Comparison.Extract_TSR,[0.22654;0.22642],AbsTol=1e-5);
            testCase.verifyEqual(r.Comparison.Extract_PMP,[0.24130;0.24141],AbsTol=1e-5);
        end

        function imputationResultsMatchTheLessonText(testCase)
            % PCA fills the hidden absorbances about 21 times better, yet
            % gives the larger pooled out-of-fold extract RMSE.
            r = runLesson("beerImputationCheck");
            testCase.verifyEqual(r.Comparison.AbsorbanceRMSE,[0.038102;0.001850], ...
                RelTol=1e-3);
            testCase.verifyEqual(r.Comparison.ExtractRMSECV,[0.89058;0.93078],AbsTol=1e-5);
            testCase.verifyGreaterThan(r.Comparison.ExtractRMSECV(2), ...
                r.Comparison.ExtractRMSECV(1));
            testCase.verifyGreaterThanOrEqual(r.Iterations,28);
            testCase.verifyLessThanOrEqual(r.Iterations,62);
            % no imputed absorbance outside twice the measured range
            testCase.verifyLessThan(r.ImputedRange(:,1),2*r.ImputedRange(:,2));
        end

        function predictedRowsUseOnlyTheirTrainingMeans(testCase)
            r = runLesson("beerImputationCheck");
            [x,y] = beerGrid();
            testCase.verifyEqual(r.Fold,mod((0:39)',5)+1);
            testCase.verifySize(r.OutOfFoldPredictions,[40 2]);
            testCase.verifyTrue(all(isfinite(r.OutOfFoldPredictions),'all'));
            testCase.verifyEqual(r.Comparison.ExtractRMSECV, ...
                vecnorm(r.OutOfFoldPredictions-y,2,1)'/sqrt(numel(y)),AbsTol=1e-12);
            [i,j] = ndgrid(1:size(x,1),1:size(x,2));
            x(mod(7*i+j,19)==0) = NaN;
            for k = 1:5
                test = r.Fold==k;
                training = x(~test,:);
                mu = repmat(mean(training,1,'omitnan'),size(training,1),1);
                gaps = isnan(training);
                training(gaps) = mu(gaps);
                expected = fit(patworks.regression.PLS(NumComponents=3, ...
                    StoreCovariance=true),training,y(~test));
                testCase.verifyEqual(r.OutOfFoldPredictions(test,1), ...
                    predict(expected,x(test,:),MissingX="tsr"),AbsTol=1e-10);
                testCase.verifyEqual(r.Metrics.TrainingGaps(k),nnz(gaps));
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
