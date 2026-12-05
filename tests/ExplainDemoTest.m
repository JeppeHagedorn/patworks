classdef ExplainDemoTest < matlab.unittest.TestCase
    %ExplainDemoTest - Check analytical evidence in the spectral walkthrough
    methods (TestClassSetup)
        function addFolders(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root,'examples')));
        end
    end
    methods (Test)
        function nativeWalkthroughRetainsItsIndependentAnalyticalChecks(testCase)
            result=demoSpectralExplainability(Visible="off",IncludeSVM=false,PauseBetweenSteps=false);
            testCase.addTeardown(@() close(result.Figures));
            testCase.verifyEqual(result.Status,"passed");
            testCase.verifyLessThan(result.Metrics.AnalyticalShapleyMaxError,1e-9);
            testCase.verifyLessThan(result.Metrics.LocalAccountingMaxError,1e-9);
            testCase.verifyFalse(result.Metrics.SVMIncluded);
            testCase.verifyEqual(result.Importance.Work.Fits,0);
        end
    end
end
