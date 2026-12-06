classdef ExplainMathWorksTest < matlab.unittest.TestCase
    %ExplainMathWorksTest - Qualify optional full-pipeline MATLAB bridges
    methods (TestClassSetup)
        function addRoot(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function capabilityReportsDependencyWithoutFittingAnything(testCase)
            [available,reason]=patworks.explain.mathworksAvailable("shapley");
            testCase.verifyClass(available,'logical');
            testCase.verifySize(available,[1 1]);
            testCase.verifyClass(reason,'string');
        end
        function unsupportedGroupingCannotBeSilentlyDiscarded(testCase)
            testCase.verifyError(@() patworks.explain.mathworksExplain( ...
                @(X) sum(X,2),[1 2],[0 0;2 2],VariableGroups={[1 2]}), ...
                'patworks:explain:UnsupportedGroups');
        end
    end
    methods (Test,TestTags={'Statistics','Integration'})
        function publicMathWorksShapleyReconstructsKnownLinearPrediction(testCase)
            [available,reason]=patworks.explain.mathworksAvailable("shapley");
            testCase.assumeTrue(available,reason);
            stream=RandStream.getGlobalStream(); state=stream.State;
            background=[0 0;1 0;0 1;1 1]; query=[3 2];
            result=patworks.explain.mathworksExplain(@(X) 2*X(:,1)-3*X(:,2)+5, ...
                query,background,Method="shapley",MaxNumSubsets=4,Seed=21);
            values=result.Explainer.Shapley{:,2};
            testCase.verifyEqual(values,[5;-4.5],AbsTol=2e-9);
            testCase.verifyEqual(result.Explainer.Intercept+sum(values),5,AbsTol=2e-9);
            testCase.verifyEqual(result.Backend,"MathWorks");
            testCase.verifyLessThanOrEqual(result.Work.PredictionRows,100000);
            testCase.verifySameHandle(RandStream.getGlobalStream(),stream);
            testCase.verifyEqual(stream.State,state);
        end
        function limeRetainsPublicSurrogateAndReportsActualFidelity(testCase)
            [available,reason]=patworks.explain.mathworksAvailable("lime");
            testCase.assumeTrue(available,reason);
            X=[(1:16).'/16,sin((1:16).')]; query=[.3 .2];
            result=patworks.explain.mathworksExplain(@(X) 2*X(:,1)-X(:,2), ...
                query,X,Method="lime",NumSyntheticData=64,NumImportantPredictors=2,Seed=11);
            testCase.verifyEqual(result.Explainer.BlackboxFitted,.4,AbsTol=1e-12);
            testCase.verifyNotEmpty(result.Explainer.SimpleModel);
            testCase.verifyEqual(result.SurrogateAbsoluteError, ...
                abs(result.Explainer.SimpleModelFitted-result.Explainer.BlackboxFitted),AbsTol=1e-12);
            testCase.verifyEqual(result.Provenance.OutputKind,"response");
        end
    end
end
