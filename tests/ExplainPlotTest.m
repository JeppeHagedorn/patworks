classdef ExplainPlotTest < matlab.unittest.TestCase
    %ExplainPlotTest - Distinguish local, global and repeated variability
    methods (TestClassSetup)
        function addRoot(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function permutationPlotRetainsGroupNamesAndRepeatDeviation(testCase)
            result=patworks.explain.permutationImportance(@(X) sum(X,2), ...
                [(1:8).',sin((1:8).')],(1:8).',VariableGroups={1,2}, ...
                VariableGroupNames=["peak","background"],NumRepeats=3);
            [fig,ax,data]=patworks.explain.plotImportance(result,Visible="off");
            testCase.addTeardown(@() close(fig));
            testCase.verifyEqual(data.Values,result.MeanImportance);
            testCase.verifyEqual(data.Variability,result.StandardDeviation);
            testCase.verifyEqual(data.VariabilityKind,"repeat-standard-deviation");
            testCase.verifyEqual(string(ax.XTickLabel),["peak";"background"]);
        end
        function physicalAxisUsesRawSingletonFeatureCoordinates(testCase)
            result=patworks.explain.permutationImportance(@(X) sum(X,2), ...
                [(1:6).',sin((1:6).')],(1:6).',NumRepeats=2);
            [fig,ax,data]=patworks.explain.plotImportance(result,Visible="off",Axis=[1300 1400]);
            testCase.addTeardown(@() close(fig));
            testCase.verifyEqual(data.Axis,[1300;1400]);
            testCase.verifyEqual(data.XAxis,data.Axis);
            testCase.verifyTrue(isgraphics(ax,'axes'));
            testCase.verifySize(colormap(ax),[256 3]);
        end
        function localShapleyDisplayKeepsSignedValuesAndPathVariability(testCase)
            result=patworks.explain.permutationShapley(@(X) X(:,1).*X(:,2), ...
                [3 4;1 2],[0 0;1 1],NumPermutations=5);
            [fig,~,data]=patworks.explain.plotImportance(result,Visible="off",SampleIndex=2);
            testCase.addTeardown(@() close(fig));
            testCase.verifyEqual(data.Values,result.Values(2,:).');
            testCase.verifyEqual(data.Variability,result.StandardDeviation(2,:).');
            testCase.verifyEqual(data.Mode,"local");
        end
        function groupedFeaturesRejectAmbiguousSingleWavelengthLabels(testCase)
            result=patworks.explain.permutationImportance(@(X) sum(X,2), ...
                ones(5,2),ones(5,1),VariableGroups={[1 2]},NumRepeats=2);
            testCase.verifyError(@() patworks.explain.plotImportance( ...
                result,Visible="off",Axis=[1300 1400]), ...
                'patworks:explain:PlotAxis');
        end
    end
end
