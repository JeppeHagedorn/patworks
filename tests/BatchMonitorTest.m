classdef BatchMonitorTest < matlab.unittest.TestCase
    %BatchMonitorTest - Check fitted calibration and future-batch summaries
    methods (TestClassSetup)
        function addProject(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test)
        function identicalBatchesHaveZeroDistributionAndMeanShift(testCase)
            X=data(); monitor=fit(patworks.monitoring.BatchMonitor(NumComponents=2),X);
            actual=monitor.compare(X);
            testCase.verifyEqual(actual.StandardizedMeanShift,zeros(1,4),AbsTol=1e-14);
            testCase.verifyEqual(actual.PSI,zeros(1,4),AbsTol=1e-14);
            testCase.verifyEqual(actual.Q,monitor.CalibrationQ,AbsTol=1e-12);
            testCase.verifyEqual(actual.T2,monitor.CalibrationT2,AbsTol=1e-12);
        end
        function identicalProportionsDoNotDriftWhenBatchSizeChanges(testCase)
            X=[0 0;1 1];
            monitor=fit(patworks.monitoring.BatchMonitor(NumComponents=1,NumBins=10),X);
            actual=monitor.compare(repmat(X,100,1));
            testCase.verifyEqual(actual.PSI,[0 0],AbsTol=1e-14);
            testCase.verifyFalse(actual.PSIFlag);
            testCase.verifyEqual(actual.StandardizedMeanShift,[0 0],AbsTol=1e-14);
        end
        function futureBatchesCannotUpdateReferenceStatistics(testCase)
            X=data(); monitor=fit(patworks.monitoring.BatchMonitor(NumComponents=2),X);
            before=monitor.ReferenceMean;
            shifted=monitor.compare(X+20);
            actual=monitor.compare(X);
            testCase.verifyEqual(monitor.ReferenceMean,before);
            testCase.verifyTrue(shifted.MeanShiftFlag);
            testCase.verifyEqual(actual.StandardizedMeanShift,zeros(1,4),AbsTol=1e-14);
        end
        function psiMatchesSmoothedTwoBinCalculation(testCase)
            X=(1:8).'; monitor=fit(patworks.monitoring.BatchMonitor( ...
                NumComponents=1,NumBins=2,PseudoCount=.5),X);
            actual=monitor.compare(100*ones(8,1));
            p=[.5 .5]; q=[.5 8.5]/9;
            testCase.verifyEqual(actual.PSI,sum((q-p).*log(q./p)),AbsTol=1e-12);
            testCase.verifyEqual(actual.BatchBinCounts{1},[0 8]);
            testCase.verifyEqual(monitor.ReferenceBinCounts{1},[4 4]);
        end
        function constantVariablesHaveExplicitUndefinedT2(testCase)
            monitor=fit(patworks.monitoring.BatchMonitor(NumComponents=1),ones(8,2));
            actual=monitor.compare(11*ones(3,2));
            testCase.verifyFalse(actual.DefinedT2);
            testCase.verifyTrue(all(isnan(actual.T2)));
            testCase.verifyTrue(actual.MeanShiftFlag);
            testCase.verifyEqual(actual.StandardizedMeanShift,[10 10]);
            testCase.verifyTrue(all(isfinite(actual.PSI)));
        end
        function featureSchemaRejectsReorderedAxesAndUnits(testCase)
            X=data(); metadata=struct('XAxis',[100 200 300 400],'XAxisUnits',"nm");
            monitor=fit(patworks.monitoring.BatchMonitor(NumComponents=2),X,Metadata=metadata);
            bad=metadata; bad.XAxis=fliplr(metadata.XAxis);
            testCase.verifyError(@() monitor.compare(X,Metadata=bad), ...
                'patworks:io:FeatureAxis');
        end
        function fittedPrefixPreservesSelectedPhysicalCoordinates(testCase)
            X=data();
            metadata=struct('XAxis',[100 200 300 400],'XAxisUnits',"nm");
            prefix=patworks.Pipeline({patworks.preprocessing.IndexSelector(Features=[1 3]), ...
                patworks.preprocessing.StandardScaler(WithStd=false)});
            monitor=fit(patworks.monitoring.BatchMonitor(NumComponents=1,Preprocessing=prefix), ...
                data(),Metadata=metadata);
            actual=monitor.compare(data(),Metadata=metadata);
            testCase.verifyEqual(actual.Axis,[100 300]);
            testCase.verifyEqual(actual.XAxis,actual.Axis);
            testCase.verifyEqual(monitor.Axis,[100 300]);
            testCase.verifyEqual(monitor.Preprocessing.Steps{2}.Mean,mean(X(:,[1 3]),1),AbsTol=1e-12);
        end
        function calibrationThresholdIsStatedOrderStatistic(testCase)
            monitor=fit(patworks.monitoring.BatchMonitor(NumComponents=1,Confidence=.75),data());
            q=sort(monitor.CalibrationQ); t2=sort(monitor.CalibrationT2);
            testCase.verifyEqual(monitor.QLimit,q(ceil(.75*numel(q))));
            testCase.verifyEqual(monitor.T2Limit,t2(ceil(.75*numel(t2))));
            testCase.verifyEqual(monitor.ThresholdMethod,"empirical-calibration");
        end
        function stochasticPrefixesAndUnfittedUseAreRejected(testCase)
            monitor=patworks.monitoring.BatchMonitor();
            testCase.verifyError(@() monitor.compare(data()),'patworks:estimator:NotFitted');
            testCase.verifyError(@() patworks.monitoring.BatchMonitor( ...
                Preprocessing=patworks.augmentation.AddNoise(Seed=1)), ...
                'patworks:monitoring:StochasticPrefix');
        end
        function monitorDoesNotConsumeGlobalRandomness(testCase)
            stream=RandStream.getGlobalStream(); state=stream.State;
            monitor=fit(patworks.monitoring.BatchMonitor(NumComponents=2),data());
            actual=monitor.compare(data()+1);
            testCase.verifySize(actual.PSI,[1 4]);
            testCase.verifySameHandle(RandStream.getGlobalStream(),stream);
            testCase.verifyEqual(stream.State,state);
        end
    end
end

function X=data()
    rows=(1:16).'; X=[sin(rows),cos(rows),rows/8,sin(2*rows)];
end
