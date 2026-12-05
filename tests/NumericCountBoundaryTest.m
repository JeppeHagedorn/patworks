classdef NumericCountBoundaryTest < matlab.unittest.TestCase
    %NumericCountBoundaryTest - Preserve numeric option semantics
    methods (TestClassSetup)
        function addProject(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test)
        function integerHistogramSettingsMatchFloatingSettings(testCase)
            x=(1:11).'; X=[x x.^2 sin(x)];
            floating=fit(patworks.monitoring.BatchMonitor( ...
                NumComponents=1,NumBins=3,PseudoCount=1),X);
            integer=fit(patworks.monitoring.BatchMonitor( ...
                NumComponents=uint8(1),NumBins=uint8(3),PseudoCount=uint8(1)),X);
            testCase.verifyEqual(integer.ReferenceBinCounts,floating.ReferenceBinCounts);
            testCase.verifyEqual(integer.compare(X+1).PSI,floating.compare(X+1).PSI,AbsTol=1e-12);
        end
        function integerZeroToleranceCannotRoundCandidateLosses(testCase)
            rows=(1:30).'; X=cos(pi*(rows-.5)*(1:6)/30);
            y=.01*(X(:,1)-X(:,5)); folds=mod(rows,3)+1;
            floating=patworks.modelSelection.multiIntervalPLSSearch(X,y, ...
                Width=2,Components=1:2,FoldIDs=folds,Strategy='exhaustive', ...
                MaxIntervals=2,ImprovementTolerance=0);
            integer=patworks.modelSelection.multiIntervalPLSSearch(X,y, ...
                Width=2,Components=1:2,FoldIDs=folds,Strategy='exhaustive', ...
                MaxIntervals=2,ImprovementTolerance=uint8(0));
            testCase.verifyEqual(integer.SelectedIntervalIndices,floating.SelectedIntervalIndices);
            testCase.verifyEqual(integer.BestScore,floating.BestScore,AbsTol=1e-12);
        end
    end
end
