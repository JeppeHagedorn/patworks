classdef ConformalExpansionTest < matlab.unittest.TestCase
    %ConformalExpansionTest - Check independent calibration and quantiles
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function finiteSampleOrderStatisticSetsTheInterval(testCase)
            [X,y,Xcal,ycal,Xtest] = data();
            wrapper = patworks.regression.SplitConformalRegressor(template(),Coverage=.8);
            fitted = wrapper.fitCalibration(X,y,Xcal,ycal);
            [lower,upper,prediction,info] = fitted.predictInterval(Xtest);
            testCase.verifyEqual(lower,prediction-1.6,AbsTol=2e-12);
            testCase.verifyEqual(upper,prediction+1.6,AbsTol=2e-12);
            testCase.verifyEqual(info.QuantileRank,5);
            testCase.verifyFalse(wrapper.IsFitted);
        end
        function attainableCoverageUsesItsOwnRank(testCase)
            % 55 of 100 is exactly 0.55, but 0.55*100 rounds to just above
            % 55 and its ceil gave rank 56.
            [X,y,~,~,query] = data();
            wrapper = patworks.regression.SplitConformalRegressor(template(),Coverage=.55);
            fitted = wrapper.fitCalibration(X,y,zeros(99,size(X,2)),(1:99).');
            [~,~,~,exact] = fitted.predictInterval(query);
            [~,~,~,above] = fitted.predictInterval(query,Coverage=.55+eps(.55));
            testCase.verifyEqual(exact.QuantileRank,55);
            testCase.verifyEqual(above.QuantileRank,56);
        end
        function unattainableFiniteQuantileReturnsUnboundedIntervals(testCase)
            [X,y,Xcal,ycal,Xtest] = data();
            fitted = patworks.regression.SplitConformalRegressor(template(),Coverage=.99);
            fitted = fitted.fitCalibration(X,y,Xcal,ycal);
            [lower,upper,prediction,info] = fitted.predictInterval(Xtest);
            testCase.verifyEqual(lower,-inf(size(prediction)));
            testCase.verifyEqual(upper,inf(size(prediction)));
            testCase.verifyTrue(info.Unbounded);
        end
        function coverageRequestsProduceNestedIntervals(testCase)
            [X,y,Xcal,ycal,Xtest] = data();
            fitted = patworks.regression.SplitConformalRegressor(template());
            fitted = fitted.fitCalibration(X,y,Xcal,ycal);
            [lowSmall,highSmall] = fitted.predictInterval(Xtest,Coverage=.5);
            [lowLarge,highLarge] = fitted.predictInterval(Xtest,Coverage=.8);
            testCase.verifyLessThanOrEqual(lowLarge,lowSmall);
            testCase.verifyGreaterThanOrEqual(highLarge,highSmall);
        end
        function calibrationLabelsNeverRefitThePointEstimator(testCase)
            [X,y,Xcal,ycal,Xtest] = data();
            wrapper = patworks.regression.SplitConformalRegressor(template(),Coverage=.8);
            first = wrapper.fitCalibration(X,y,Xcal,ycal);
            second = wrapper.fitCalibration(X,y,Xcal,ycal+100);
            testCase.verifyEqual(second.predict(Xtest),first.predict(Xtest),AbsTol=1e-12);
            [firstLow,firstHigh] = first.predictInterval(Xtest);
            [secondLow,secondHigh] = second.predictInterval(Xtest);
            testCase.verifyGreaterThan(secondHigh-secondLow,firstHigh-firstLow);
        end
        function internalCalibrationIsDisjointAndTrainOnly(testCase)
            [X,y] = data();
            wrapper = patworks.regression.SplitConformalRegressor(template(), ...
                CalibrationFraction=.25,Seed=33);
            fitted = wrapper.fit(X,y);
            testCase.verifyEmpty(intersect(fitted.TrainingIndices,fitted.CalibrationIndices));
            testCase.verifyEqual(sort([fitted.TrainingIndices;fitted.CalibrationIndices]), ...
                (1:size(X,1)).');
            testCase.verifyEqual(fitted.FittedEstimator.XMean, ...
                mean(X(fitted.TrainingIndices,:),1),AbsTol=1e-12);
        end
        function groupCalibrationUsesIndependentGroupMaxima(testCase)
            t = (1:60).'/20;
            X = [t,t.^2]; y = 2*t+.01*cos(t);
            groups = repelem((1:12).',5);
            wrapper = patworks.regression.SplitConformalRegressor(template(), ...
                CalibrationFraction=.25,GroupField="Batch");
            fitted = wrapper.fit(X,y,Metadata=struct('Batch',groups));
            testCase.verifyEmpty(intersect(groups(fitted.TrainingIndices), ...
                groups(fitted.CalibrationIndices)));
            testCase.verifyEqual(fitted.CalibrationCount,numel(unique(groups(fitted.CalibrationIndices))));
        end
        function multiresponseMarginalIntervalsKeepResponseUnits(testCase)
            [X,y,Xcal,ycal,Xtest] = data();
            fitted = patworks.regression.SplitConformalRegressor(template(),Coverage=.8);
            fitted = fitted.fitCalibration(X,[y 10*y],Xcal,[ycal 10*ycal]);
            [lower,upper,prediction] = fitted.predictInterval(Xtest);
            testCase.verifySize(prediction,[size(Xtest,1) 2]);
            testCase.verifyEqual(upper-lower,repmat([3.2 32],size(Xtest,1),1),AbsTol=2e-10);
        end
        function fittedIntervalsSurvivePersistence(testCase)
            [X,y,Xcal,ycal,Xtest] = data();
            fitted = patworks.regression.SplitConformalRegressor(template(),Coverage=.8);
            fitted = fitted.fitCalibration(X,y,Xcal,ycal);
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file = fullfile(folder,'fitted.mat');
            save(file,'fitted'); restored = load(file,'fitted');
            [expectedLow,expectedHigh] = fitted.predictInterval(Xtest);
            [actualLow,actualHigh] = restored.fitted.predictInterval(Xtest);
            testCase.verifyEqual(actualLow,expectedLow,AbsTol=1e-12);
            testCase.verifyEqual(actualHigh,expectedHigh,AbsTol=1e-12);
        end
        function jointScoresCalibrateAllResponsesTogether(testCase)
            [X,y,Xcal,ycal,Xtest] = data();
            secondCalibration = 20*Xcal(:,1)+10*flipud([.1;.2;.4;.8;1.6]);
            fitted = patworks.regression.SplitConformalRegressor(template(), ...
                Coverage=.5,Method="joint");
            fitted = fitted.fitCalibration(X,[y 10*y],Xcal,[ycal secondCalibration]);
            [lower,upper,~,info] = fitted.predictInterval(Xtest);
            testCase.verifyEqual(upper-lower,repmat([1.6 16],size(Xtest,1),1),AbsTol=2e-10);
            testCase.verifyEqual(info.Method,"joint");
            testCase.verifySize(fitted.CalibrationScores,[5 1]);
        end
    end
end

function model = template()
    model = patworks.regression.PLS(NumComponents=1,Scale=false);
end

function [X,y,Xcal,ycal,Xtest] = data()
    t = linspace(-1,1,20).';
    X = [t,t.^2]; y = 2*t;
    base = template(); base = base.fit(X,y);
    tc = [-.9;-.4;.1;.5;.95]; Xcal = [tc,tc.^2];
    ycal = base.predict(Xcal)+[.1;.2;.4;.8;1.6];
    tt = [-.7;.3;.8]; Xtest = [tt,tt.^2];
end
