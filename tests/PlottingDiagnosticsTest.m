classdef PlottingDiagnosticsTest < matlab.unittest.TestCase
    %PlottingDiagnosticsTest - Verify diagnostic numerical conventions

    methods (Test)
        function qqUsesFillibenPositionsAndLeastSquaresReference(testCase)
            plotObject = patworks.plotting.QQPlot([-2;0;2]);

            data = plotObject.getData();
            endpoint = -sqrt(2)*erfcinv(2*0.5^(1/3));

            testCase.verifyEqual(data.X,[-endpoint;0;endpoint],AbsTol=1e-12);
            testCase.verifyEqual(data.Y,[-2;0;2]);
            testCase.verifyEqual(data.Slope,2/endpoint,AbsTol=1e-12);
            testCase.verifyEqual(data.Intercept,0,AbsTol=eps);
            testCase.verifyEqual(data.RValue,1,AbsTol=1e-12);
        end

        function qqFalseConfidenceBandStillEnablesSourceDefault(testCase)
            plotObject = patworks.plotting.QQPlot( ...
                [-1;0;2;3],AddConfidenceBand=false);

            data = plotObject.getData();

            testCase.verifyEqual(data.ConfidenceLevel,0.95);
            testCase.verifySize(data.BandLower,[4 1]);
            testCase.verifyGreaterThan(data.BandUpper,data.BandLower);
        end

        function residualBandsUsePopulationRatherThanSampleDeviation(testCase)
            plotObject = patworks.plotting.YResidualsPlot( ...
                [-1;0;1],AddConfidenceBand=false);

            data = plotObject.getData();

            testCase.verifyEqual(data.X,[1;2;3]);
            testCase.verifyEqual(data.NStd,2);
            testCase.verifyEqual(data.BandLower,-2*sqrt(2/3),AbsTol=1e-12);
            testCase.verifyEqual(data.BandUpper,2*sqrt(2/3),AbsTol=1e-12);
        end

        function distributionUsesSampleSpreadAndBiasedHigherMoments(testCase)
            plotObject = patworks.plotting.ResidualDistributionPlot( ...
                [-1;0;1],Bins=[-2 0 2],Density=false);

            data = plotObject.getData();

            testCase.verifyEqual(data.Edges,[-2;0;2]);
            testCase.verifyEqual(data.Counts,[1;2]);
            testCase.verifyEqual(data.Mean,0,AbsTol=eps);
            testCase.verifyEqual(data.Std,1,AbsTol=eps);
            testCase.verifyEqual(data.Skewness,0,AbsTol=eps);
            testCase.verifyEqual(data.Kurtosis,-1.5,AbsTol=1e-12);
            testCase.verifyEmpty(data.NormalX);
        end

        function predictedRangeIncludesBothObservedAndPredictedExtremes(testCase)
            plotObject = patworks.plotting.PredictedVsActualPlot( ...
                [-1;1;2],[-3;0;5]);

            data = plotObject.getData();

            testCase.verifyEqual(data.IdealX,[-3;5]);
            testCase.verifyEqual(data.IdealY,[-3;5]);
        end

        function selectsNegativeTargetIndicesForCompatibleSourceClasses(testCase)
            residual = [-1 3;0 1;2 -2;1 4];
            qq = patworks.plotting.QQPlot(residual,TargetIndex=-1);
            distribution = patworks.plotting.ResidualDistributionPlot(residual,TargetIndex=-1);

            qqData = qq.getData();

            testCase.verifyEqual(qqData.Y,sort(residual(:,2)));
            testCase.verifyEqual(distribution.Mean,mean(residual(:,2)),AbsTol=eps);
        end

        function rejectsMismatchedPredictorPointsAndTooFewQuantiles(testCase)
            testCase.verifyError(@() patworks.plotting.PredictedVsActualPlot( ...
                [1;2;3],[1;2]),'patworks:plotting:ShapeMismatch');
            testCase.verifyError(@() patworks.plotting.YResidualsPlot( ...
                [1;2;3],XValues=[1 2]),'patworks:plotting:ShapeMismatch');
            testCase.verifyError(@() patworks.plotting.QQPlot([1;2]), ...
                'patworks:plotting:TooFewSamples');
        end
    end

    methods (Test, TestTags = {'Graphics','Diagnostics'})
        function defaultUnlabeledPredictionAndQQPlotsDoNotCreateLegends(testCase)
            predicted = patworks.plotting.PredictedVsActualPlot([1;2;3],[1.1;1.9;3.2]);
            qq = patworks.plotting.QQPlot([-1;0;1;2]);
            [predictionFigure,predictionAxes] = predicted.show(Visible='off');
            [qqFigure,qqAxes] = qq.show(Visible='off');
            testCase.addTeardown(@() close(predictionFigure));
            testCase.addTeardown(@() close(qqFigure));

            testCase.verifyEmpty(predictionAxes.Legend);
            testCase.verifyEmpty(qqAxes.Legend);
        end

        function composesPredictionsOnExistingAxesAndKeepsItsLabels(testCase)
            first = patworks.plotting.PredictedVsActualPlot([1;2;3],[1;2;3],Label='Train');
            second = patworks.plotting.PredictedVsActualPlot([1;2;3],[2;3;4], ...
                Label='Test',AddIdealLine=false);
            [figureHandle,axesHandle] = first.show(Visible='off',XLabel='Reference');
            testCase.addTeardown(@() close(figureHandle));

            [secondFigure,secondAxes] = second.render(axesHandle,Color='red',Marker='s');
            points = findobj(axesHandle,'Type','Scatter','DisplayName','Test');

            testCase.verifyEqual(secondFigure,figureHandle);
            testCase.verifyEqual(secondAxes,axesHandle);
            testCase.verifyEqual(axesHandle.XLabel.String,'Reference');
            testCase.verifyTrue(any(string(points.Marker)==["s","square"]));
            testCase.verifyEqual(points.CData,[1 0 0],AbsTol=eps);
        end

        function automaticCategoricalColorsWorkForNativeInspectorDefaults(testCase)
            plotObject = patworks.plotting.YResidualsPlot( ...
                [-1;0;1;2],ColorBy=["A";"B";"A";"B"],ColorMode=[]);

            [figureHandle,axesHandle] = plotObject.show(Visible='off');
            testCase.addTeardown(@() close(figureHandle));

            testCase.verifyEqual(numel(findobj(axesHandle,'Type','Scatter')),2);
            testCase.verifyEqual(string(axesHandle.Legend.String(:)), ...
                ["Residuals - A";"Residuals - B"]);
        end
    end
end
