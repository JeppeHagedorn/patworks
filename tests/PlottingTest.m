classdef PlottingTest < matlab.unittest.TestCase
    %PlottingTest - Verify native graphics interfaces and numerical utilities
    properties (TestParameter)
        plotName = {'SpectraPlot','FeatureSelectionPlot','ScoresPlot', ...
            'LoadingsPlot','DistancesPlot','ExplainedVariancePlot'}
    end
    methods (Test, TestTags={'Graphics'})
        function drawsIntoProvidedAxes(testCase,plotName)
            obj = makePlot(plotName);
            fig = figure('Visible','off');
            testCase.addTeardown(@() close(fig));
            ax = axes(fig);
            xlabel(ax,'Existing label');
            [actualFigure,actualAxes] = obj.render(ax);

            testCase.verifyEqual(actualFigure,fig);
            testCase.verifyEqual(actualAxes,ax);
            testCase.verifyEqual(ax.XLabel.String,'Existing label');
            testCase.verifyNotEmpty(ax.Children);
            testCase.verifyTrue(patworks.plotting.isDisplayable(obj));
            testCase.verifyClass(obj,'patworks.plotting.'+string(plotName));
        end

        function supportsHiddenStandaloneFigures(testCase,plotName)
            obj = makePlot(plotName);
            [fig,ax] = obj.show(Visible='off',Title='Custom figure', ...
                XLabel='Horizontal',YLabel='Vertical',FigSize=[6 4]);
            testCase.addTeardown(@() close(fig));

            testCase.verifyEqual(string(fig.Visible),"off");
            testCase.verifyEqual(ax.Title.String,'Custom figure');
            testCase.verifyEqual(ax.XLabel.String,'Horizontal');
            testCase.verifyEqual(ax.YLabel.String,'Vertical');
            testCase.verifyEqual(fig.Position(3:4),[6 4],AbsTol=0.05);
        end

        function rejectsUnmappedBackendOptions(testCase,plotName)
            obj = makePlot(plotName);

            testCase.verifyError(@() obj.show(UnknownBackendFlag=42), ...
                'patworks:plotting:InvalidOptions');
        end

        function datasetStylesUseTab10AndDistinctMarkers(testCase)
            testCase.verifyEqual(patworks.plotting.Style.DatasetColors, ...
                struct('train','#4E79A7','test','#F28E2B','val','#59A14F'));
            testCase.verifyEqual(patworks.plotting.Style.DatasetMarkers, ...
                struct('train','o','test','s','val','^'));
            testCase.verifyFalse(patworks.plotting.isDisplayable(struct));
        end

        function categoricalColorsFollowSortedTab10Order(testCase)
            actual = patworks.plotting.getColorsFromLabels(["B" "A" "B"]);
            expected = [242 142 43;78 121 167;242 142 43]/255;

            testCase.verifyEqual(actual(:,1:3),expected,AbsTol=1e-15);
            testCase.verifyEqual(actual(:,4),ones(3,1));
        end

        function scalesSpectralAndLoadingOrientations(testCase)
            x = [1 2 3 4];
            spectra = [1 2 4 8;0 3 5 7];
            spectralLimits = patworks.plotting.calculateYLimForXLim(x,spectra,[2 3]);
            loadingLimits = patworks.plotting.calculateYLimForXLim(x,spectra.',[2 3]);

            testCase.verifyEqual(spectralLimits,[1.85 5.15],AbsTol=1e-14);
            testCase.verifyEqual(loadingLimits,spectralLimits);
            testCase.verifyEqual(patworks.plotting.calculateYLimForXLim( ...
                x,spectra,[8 9]),[0 1]);
            testCase.verifyEqual(patworks.plotting.calculateYLimForXLim( ...
                x,ones(2,4),[2 3]),[0.9 1.1]);
        end

        function ellipseMatchesKnownSampleCovariance(testCase)
            [fig,ax] = patworks.plotting.setupFigure(Visible='off');
            testCase.addTeardown(@() close(fig));
            [handle,geometry] = patworks.plotting.addConfidenceEllipse( ...
                ax,[-1 0 1 0],[0 -1 0 1],NStd=2,Alpha=0.4);

            testCase.verifyEqual(geometry.Center,[0 0]);
            testCase.verifyEqual(geometry.Covariance,eye(2)*2/3,AbsTol=1e-15);
            testCase.verifyEqual(geometry.Width,4*sqrt(2/3),AbsTol=1e-14);
            testCase.verifyEqual(geometry.Height,geometry.Width,AbsTol=1e-14);
            testCase.verifyEqual(handle.FaceAlpha,0.4);
            testCase.verifyEqual(handle.EdgeAlpha,0.4);
            testCase.verifyError(@() patworks.plotting.addConfidenceEllipse( ...
                ax,[1 2],[3 4]),'patworks:plotting:InvalidEllipse');
        end

        function sampleCoordinatesUseOneBasedMatlabIndexing(testCase)
            distance = patworks.plotting.DistancesPlot([3 4 2]);
            loadings = patworks.plotting.LoadingsPlot([1 2;3 4;5 6]);

            testCase.verifyEqual(distance.getData().X,[1;2;3]);
            testCase.verifyEqual(loadings.getData().X,[1;2;3]);
        end

        function excludedIntervalsHandleDecreasingCoordinates(testCase)
            obj = patworks.plotting.FeatureSelectionPlot( ...
                [10 8 6 4 2],[1 2 3 2 1],[true false false true false]);

            testCase.verifyEqual(obj.getData().ExcludedRegions,[6 8;2 2]);
        end

        function rejectsInvalidComponentsAndDimensions(testCase)
            testCase.verifyError(@() patworks.plotting.ScoresPlot( ...
                ones(4,2),Components=[1 1]),'patworks:plotting:InvalidComponents');
            testCase.verifyError(@() patworks.plotting.LoadingsPlot( ...
                ones(4,2),Components=3),'patworks:plotting:InvalidComponents');
            testCase.verifyError(@() patworks.plotting.SpectraPlot( ...
                1:3,ones(2,4)),'patworks:plotting:InvalidDimensions');
        end

        function featureSelectionUsesZoomPersistentConstantRegions(testCase)
            obj = patworks.plotting.FeatureSelectionPlot( ...
                [1000 1100 1200 1300 1400],[1 2 3 2 1;1.2 1.8 2.9 2.1 1.1], ...
                [true false false true false]);
            [fig,ax] = obj.show(Visible='off');
            testCase.addTeardown(@() close(fig));

            regions = findall(ax,'Type','ConstantRegion');
            singleLines = findall(ax,'Type','ConstantLine');
            spectraLines = findobj(ax,'Type','Line');
            testCase.verifyNotEmpty(regions);
            testCase.verifyNotEmpty(singleLines);
            testCase.verifyEqual(numel(spectraLines),2);
            testCase.verifyNotEmpty(ax.Legend.ItemHitFcn);
        end

        function scoresAndParityPlotsAnnotateVarianceAndModelSpecs(testCase)
            scoresPlot = patworks.plotting.ScoresPlot([1 2;2 1;3 4;4 3], ...
                ComponentLabel='LV',ExplainedVariance=[0.584 0.193], ...
                ExplainedYVariance=[0.712 0.165]);
            [sFig,sAx] = scoresPlot.show(Visible='off');
            testCase.addTeardown(@() close(sFig));
            testCase.verifyEqual(string(sAx.XLabel.String),"LV1 (58.4% X, 71.2% Y)");
            testCase.verifyEqual(string(sAx.YLabel.String),"LV2 (19.3% X, 16.5% Y)");

            calPlot = patworks.plotting.PredictedVsActualPlot([1;2;3;4],[1.1;1.9;3.05;3.95], ...
                Label='Calibration',NumComponents=3,CVRMSE=0.14,Units='°P');
            testPlot = patworks.plotting.PredictedVsActualPlot([1.5;2.5;3.5],[1.6;2.4;3.55], ...
                Label='Test',AddIdealLine=false);
            [pFig,pAx] = calPlot.show(Visible='off');
            testCase.addTeardown(@() close(pFig));
            testPlot.render(pAx,Color='#F28E2B',Marker='s');

            boxObj = findobj(pAx,'Tag','PATworksMetricsBox');
            testCase.verifyEqual(numel(boxObj),1);
            boxText = string(boxObj.String);
            testCase.verifyTrue(any(contains(boxText,"#LVs = 3")));
            testCase.verifyTrue(any(contains(boxText,"RMSEC")));
            testCase.verifyTrue(any(contains(boxText,"RMSEP")));

            % Verify interactive legend ItemHitFcn toggles peer visibility
            scatterSeries = findobj(pAx,'Type','Scatter','DisplayName','Test');
            testCase.verifyEqual(string(scatterSeries.Visible),"on");
            pAx.Legend.ItemHitFcn(pAx.Legend,struct('Peer',scatterSeries));
            testCase.verifyEqual(string(scatterSeries.Visible),"off");
        end

        function loadingsAndComponentSelectionAvoidOccupiedCorners(testCase)
            % Right-edge loading spike should place legend in open northwest corner
            wl = linspace(600,1900,80).';
            P = [zeros(60,2); [linspace(0,0.8,20).', linspace(0,0.6,20).']];
            [lFig,lAx] = patworks.plotting.LoadingsPlot(P,FeatureNames=wl,Components=1:2).show(Visible='off');
            testCase.addTeardown(@() close(lFig));
            testCase.verifyEqual(string(lAx.Legend.Location),"northwest");

            % Decreasing RMSECV elbow along bottom-right should keep metricsBox out of bottom plateau
            results = table(ones(8,1),(1:8).',[10;6.2;4.8;4.5;4.35;4.28;4.38;4.50], ...
                [8;7;6;4;2;1;3;5],repmat("passed",8,1), ...
                'VariableNames',{'PreprocessingCandidate','NumComponents','MeanScore','Rank','Status'});
            search = struct('Results',results,'BestIndex',5,'Scoring',"rmse", ...
                'Direction',"minimize",'ScoreTolerance',0.15,'Aggregation',"pooled");
            [cFig,cView] = patworks.plotting.plotPLSComponentSelection(search,Visible="off");
            testCase.addTeardown(@() close(cFig));
            mb = findobj(cView.Axes,'Tag','PATworksMetricsBox');
            testCase.verifyEqual(numel(mb),1);
            % The card must sit above the RMSECV plateau (components 4-8).
            % Compare normalized heights rather than a fixed fraction, because
            % text extents (and hence the card size) depend on the platform font.
            ax = cView.Axes(1);
            plateauTop = (max(results.MeanScore(4:end))-ax.YLim(1))/diff(ax.YLim);
            testCase.verifyGreaterThan(mb.Position(2),plateauTop);
        end
    end
end

function obj = makePlot(name)
    switch name
        case 'SpectraPlot'
            obj = patworks.plotting.SpectraPlot(1:4,[1 2 3 2;2 3 2 1]);
        case 'FeatureSelectionPlot'
            obj = patworks.plotting.FeatureSelectionPlot( ...
                1:4,[1 2 3 2;2 3 2 1],[true false false true]);
        case 'ScoresPlot'
            obj = patworks.plotting.ScoresPlot([1 2;2 1;3 4;4 3]);
        case 'LoadingsPlot'
            obj = patworks.plotting.LoadingsPlot([1 2;2 3;3 1;4 2]);
        case 'DistancesPlot'
            obj = patworks.plotting.DistancesPlot([1 2 3 2]);
        case 'ExplainedVariancePlot'
            obj = patworks.plotting.ExplainedVariancePlot([0.6 0.3 0.08]);
    end
end
