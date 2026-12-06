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
        function globalShapleyDisplayAveragesAbsoluteValuesOverQueryRows(testCase)
            % f = x1 - x2 is additive, so every group order gives the same
            % contribution: (x - mean of the background) times the coefficient.
            result=additiveShapley();
            testCase.verifyEqual(result.Values,[2.5 -3.5;0.5 -1.5],AbsTol=1e-12);
            [fig,~,data]=patworks.explain.plotImportance(result,Visible="off");
            testCase.addTeardown(@() close(fig));
            testCase.verifyEqual(data.Values,[1.5;2.5],AbsTol=1e-12);
            testCase.verifyEqual(data.Variability,sqrt(2)*[1;1],AbsTol=1e-12);
            testCase.verifyEqual(data.Mode,"global");
            testCase.verifyEqual(data.VariabilityKind,"between-query-standard-deviation");
        end
        function negativeLocalValuesGetAZeroLineOnAPhysicalAxis(testCase)
            result=additiveShapley();
            [fig,ax,data]=patworks.explain.plotImportance(result,Visible="off", ...
                SampleIndex=1,Axis=[1300 1400]);
            testCase.addTeardown(@() close(fig));
            testCase.verifyEqual(data.Values,[2.5;-3.5],AbsTol=1e-12);
            testCase.verifyEqual(data.Axis,[1300;1400]);
            zeroLine=findall(ax,'Type','ConstantLine');
            testCase.verifyNumElements(zeroLine,1);
            testCase.verifyEqual(zeroLine.Value,0);
        end
        function manySingletonFeaturesDrawASortedLineWithASpreadBand(testCase)
            % Only column 3 is used, so it alone has importance. The axis is
            % given in descending order; the line must be drawn ascending.
            X=reshape(1:8*24,8,24);
            result=patworks.explain.permutationImportance(@(X) X(:,3),X,X(:,3),NumRepeats=2);
            coordinates=linspace(2500,1100,24);
            [fig,ax,data]=patworks.explain.plotImportance(result,Visible="off",Axis=coordinates);
            testCase.addTeardown(@() close(fig));
            testCase.verifyEqual(data.Axis,coordinates(:));
            testCase.verifyEqual(data.Values([1 2 4:24]),zeros(23,1));
            testCase.verifyGreaterThan(data.Values(3),0);
            curve=findall(ax,'Type','line','DisplayName','Importance');
            testCase.verifyNumElements(curve,1);
            testCase.verifyEqual(curve.XData,fliplr(coordinates));
            testCase.verifyEqual(curve.YData,flipud(data.Values).');
            band=findall(ax,'Type','patch');
            testCase.verifyNumElements(band,1);
            testCase.verifyNumElements(band.XData,48);
        end
        function drawsIntoExistingAxesAndRejectsOtherParents(testCase)
            result=patworks.explain.permutationImportance(@(X) sum(X,2), ...
                [(1:6).',sin((1:6).')],(1:6).',NumRepeats=2);
            host=figure(Visible="off");
            testCase.addTeardown(@() close(host));
            target=axes(host);
            [fig,ax]=patworks.explain.plotImportance(result,Parent=target);
            testCase.verifySameHandle(ax,target);
            testCase.verifySameHandle(fig,host);
            testCase.verifyNumElements(findall(target,'Type','bar'),1);
            testCase.verifyError(@() patworks.explain.plotImportance(result,Parent=host), ...
                'patworks:explain:PlotAxes');
        end
        function rejectsStructsThatAreNotExplanationsAndRowsOutOfRange(testCase)
            testCase.verifyError(@() patworks.explain.plotImportance(struct('Values',1)), ...
                'patworks:explain:PlotResult');
            testCase.verifyError(@() patworks.explain.plotImportance( ...
                struct('Groups',{{1}},'Provenance',struct())), ...
                'patworks:explain:PlotResult');
            result=additiveShapley();
            testCase.verifyError(@() patworks.explain.plotImportance(result,SampleIndex=3), ...
                'patworks:explain:PlotSample');
            testCase.verifyError(@() patworks.explain.plotImportance(result,SampleIndex=1.5), ...
                'patworks:explain:PlotSample');
        end
    end
end
function result=additiveShapley()
    %additiveShapley - Two rows of f = x1 - x2 against the background [0 0; 1 1]
    result=patworks.explain.permutationShapley(@(X) X(:,1)-X(:,2), ...
        [3 4;1 2],[0 0;1 1],NumPermutations=5);
end
