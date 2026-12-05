classdef TargetDetectionPlotTest < matlab.unittest.TestCase
    methods (TestClassSetup)
        function addProject(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test)
        function cubeKeepsPixelOrientationTargetAndMask(testCase)
            result = exampleResult();
            [fig,axesHandles] = patworks.plotting.plotTargetDetection( ...
                result,Target=2,Visible="off");
            testCase.addTeardown(@close,fig);

            score = findobj(axesHandles(1),'Type','image');
            decisions = findobj(axesHandles(2),'Type','image');
            residual = findobj(axesHandles(3),'Type','image');
            testCase.verifyEqual(string(fig.Visible),"off");
            testCase.verifyEqual(score.CData,[2 4 6; 3 5 NaN],AbsTol=1e-14);
            testCase.verifyEqual(decisions.CData,[1 3 1; 2 4 5]);
            testCase.verifyEqual(residual.CData,[1 3 5; 2 4 NaN],AbsTol=1e-14);
            testCase.verifyEqual(logical(score.AlphaData),logical([1 1 1;1 1 0]));
            testCase.verifyEqual(axesHandles(1).YDir,'reverse');
            testCase.verifyEqual(axesHandles(2).CLim,[.5 5.5],AbsTol=1e-14);
        end
        function matrixKeepsRowIndicesAndShowsQThreshold(testCase)
            result = exampleResult();
            result.ImageSize = [];
            [fig,axesHandles] = patworks.plotting.plotTargetDetection(result,Visible="off");
            testCase.addTeardown(@close,fig);

            score = findobj(axesHandles(1),'Type','line');
            decisions = findobj(axesHandles(2),'Type','scatter');
            limit = findobj(axesHandles(3),'Type','constantline');
            testCase.verifyEqual(score.XData(:),(1:6).');
            testCase.verifyEqual(score.YData(:),[6;5;4;3;2;NaN],AbsTol=1e-14);
            testCase.verifyEqual(decisions.YData(:),[3;1;1;2;4;5]);
            testCase.verifyEqual(limit.Value,result.QLimit,AbsTol=1e-14);
            testCase.verifyEqual(string(axesHandles(2).YTickLabel), ...
                ["clutter";"possible";"detected";"no-call";"excluded"]);
        end
        function rejectsMissingTargetAndInvalidSpatialSize(testCase)
            result = exampleResult();
            testCase.verifyError(@() patworks.plotting.plotTargetDetection( ...
                result,Target=3,Visible="off"),'patworks:detection:PlotTarget');
            result.ImageSize = [3 3];
            testCase.verifyError(@() patworks.plotting.plotTargetDetection( ...
                result,Visible="off"),'patworks:detection:PlotImageSize');
        end
    end
end

function result = exampleResult()
    result = struct('Scores',[(6:-1:1).' (2:7).'],'TargetNames',["ABS","PS"], ...
        'QResiduals',(1:6).','QLimit',4.5,'ImageSize',[2 3], ...
        'Classifications',["detected" "clutter";"clutter" "possible"; ...
        "clutter" "detected";"possible" "no-call";"no-call" "clutter"; ...
        "excluded" "excluded"]);
end
