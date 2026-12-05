classdef InnerRelationsPlotTest < matlab.unittest.TestCase
    %InnerRelationsPlotTest - Verify component relations and graphics
    methods (TestClassSetup)
        function addProject(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test)
        function fitsEachCalibrationRelationIndependently(testCase)
            [T,U] = scores();
            display = patworks.plotting.InnerRelationsPlot(T,U);
            data = display.getData();
            testCase.verifyEqual(data.Components,[1 2]);
            testCase.verifyEqual([data.Calibration.Statistics.Slope],[1.5 -.5],AbsTol=2e-14);
            testCase.verifyEqual([data.Calibration.Statistics.Intercept],[.25 2.5],AbsTol=2e-14);
            testCase.verifyEqual(data.Calibration.XScores,T);
            testCase.verifyEqual(data.Calibration.YScores,U);
        end
        function heldoutOutliersCannotMoveCalibrationLines(testCase)
            [T,U] = scores();
            display = patworks.plotting.InnerRelationsPlot(T,U, ...
                XTestScores=[8 17;9 19],YTestScores=1e6*ones(2,2));
            data = display.getData();
            testCase.verifyEqual([data.Test.Statistics.Slope],[1.5 -.5],AbsTol=2e-14);
            testCase.verifyEqual([data.Test.Statistics.Intercept],[.25 2.5],AbsTol=2e-14);
            testCase.verifyGreaterThan(data.Test.Statistics(1).RMSE,9e5);
        end
        function heldoutRmseUsesCalibrationFit(testCase)
            [T,U] = scores();
            display = patworks.plotting.InnerRelationsPlot(T,U, ...
                XTestScores=[0 1;1 3],YTestScores=[1.25 3;2.75 2]);
            data = display.getData();
            testCase.verifyEqual([data.Test.Statistics.RMSE],[1 1],AbsTol=2e-14);
        end
        function selectionPreservesOriginalComponentNumbers(testCase)
            [T,U] = scores();
            display = patworks.plotting.InnerRelationsPlot(T,U, ...
                Components=[2 1],ComponentNumbers=[3 7]);
            data = display.getData();
            testCase.verifyEqual(data.Components,[7 3]);
            testCase.verifyEqual(data.Calibration.XScores,T(:,[2 1]));
        end
        function rankZeroAndMissingDirectionsStayExplicit(testCase)
            display = patworks.plotting.InnerRelationsPlot( ...
                [ones(4,1),(1:4).'],[zeros(4,1),nan(4,1)]);
            data = display.getData();
            testCase.verifyEqual(string({data.Calibration.Statistics.Status}), ...
                ["constant-x","undefined-response"]);
            testCase.verifyTrue(all(isnan([data.Calibration.Statistics.Slope])));
        end
        function rejectsPartialMissingScoresAndMismatchedSplits(testCase)
            testCase.verifyError(@() patworks.plotting.InnerRelationsPlot( ...
                (1:4).',[1;nan;2;3]),'patworks:plotting:InvalidInnerScores');
            testCase.verifyError(@() patworks.plotting.InnerRelationsPlot( ...
                (1:4).',(1:4).',XTestScores=(1:2).'), ...
                'patworks:plotting:InvalidInnerScores');
        end
    end
    methods (Test,TestTags={'Graphics'})
        function createsOnePanelPerComponent(testCase)
            [T,U] = scores();
            display = patworks.plotting.InnerRelationsPlot(T,U);
            [fig,ax] = display.show(Visible='off');
            testCase.addTeardown(@() close(fig));
            testCase.verifyNumElements(ax,2);
            testCase.verifyTrue(all(isgraphics(ax,'axes')));
            testCase.verifyTrue(contains(string(ax(1).XLabel.String),'t_1'));
            testCase.verifyTrue(contains(string(ax(1).YLabel.String),'u_1'));
            testCase.verifyTrue(patworks.plotting.isDisplayable(display));
        end
        function rendersExactScoresWithDistinctSplitMarkers(testCase)
            [T,U] = scores();
            display = patworks.plotting.InnerRelationsPlot(T,U, ...
                XTestScores=[0 1;1 3],YTestScores=[1.25 3;2.75 2]);
            [fig,ax] = display.show(Visible='off');
            testCase.addTeardown(@() close(fig));
            train = findobj(ax(1),'Type','scatter','Tag','InnerRelationsCalibration');
            heldout = findobj(ax(1),'Type','scatter','Tag','InnerRelationsTest');
            testCase.verifyEqual(train.XData(:),T(:,1));
            testCase.verifyEqual(train.YData(:),U(:,1));
            testCase.verifyNotEqual(string(train.Marker),string(heldout.Marker));
            relation = findobj(ax(1),'Type','line','Tag','InnerRelationsCalibrationFit');
            testCase.verifyEqual(relation.YData,1.5*relation.XData+.25,AbsTol=3e-14);
        end
        function composesIntoSuppliedAxesAndRestoresHold(testCase)
            [T,U] = scores();
            fig = figure('Visible','off');
            testCase.addTeardown(@() close(fig));
            ax = [axes(fig,Position=[.1 .2 .35 .6]),axes(fig,Position=[.55 .2 .35 .6])];
            xlabel(ax(1),'Caller label');
            display = patworks.plotting.InnerRelationsPlot(T,U);
            [actualFig,actualAxes] = display.render(ax);
            testCase.verifyEqual(actualFig,fig);
            testCase.verifyEqual(actualAxes,ax);
            testCase.verifyEqual(string(ax(1).XLabel.String),"Caller label");
            testCase.verifyFalse(ishold(ax(1)));
            testCase.verifyFalse(ishold(ax(2)));
        end
        function annotationsAndLabelsAreInspectable(testCase)
            [T,U] = scores();
            display = patworks.plotting.InnerRelationsPlot(T,U, ...
                Annotations=["A","B","C","D","E"], ...
                ScoreDefinition="Sequential response residuals");
            [fig,ax] = display.show(Visible='off',Title='Inner relationships');
            testCase.addTeardown(@() close(fig));
            labels = string(get(findobj(ax(1),'Type','text'),'String'));
            testCase.verifyTrue(all(ismember(["A","B","C","D","E"],labels)));
            testCase.verifyEqual(display.getData().ScoreDefinition,"Sequential response residuals");
        end
    end
end

function [T,U] = scores()
    t = (-2:2).';
    noise = [.1;-.1;0;-.1;.1];
    T = [t,2*t+1];
    U = [1.5*t+.25+noise,-t+2+2*noise];
end
