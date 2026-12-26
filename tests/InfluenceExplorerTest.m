classdef InfluenceExplorerTest < matlab.unittest.TestCase
    %InfluenceExplorerTest - Link diagnostic points to spectral identities
    methods (TestClassSetup)
        function addProject(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test)
        function startsWithoutInventedThresholdsOrSelection(testCase)
            [model,X]=fixture();
            viewer=patworks.plotting.InfluenceExplorer(model,X);
            testCase.addTeardown(@() delete(viewer));
            data=viewer.getData();
            testCase.verifyEmpty(data.Thresholds);
            testCase.verifyEmpty(viewer.Selection);
            testCase.verifyEqual(data.Convention,"native");
            testCase.verifyEqual(data.Cohorts.Calibration.QResiduals, ...
                sum(data.Cohorts.Calibration.QContributions,2),AbsTol=1e-12);
            testCase.verifyEqual(data.Cohorts.Calibration.HotellingT2, ...
                sum(data.Cohorts.Calibration.T2Contributions,2),AbsTol=1e-12);
        end
        function keepsReorderedOriginalRowsAndExclusions(testCase)
            [model,X]=fixture();
            viewer=patworks.plotting.InfluenceExplorer(model,X(1:5,:), ...
                OriginalRows=[50 12 90 7 21],IncludedRows=[4 2], ...
                SampleIDs=["A","B","C","D","E"]);
            testCase.addTeardown(@() delete(viewer));
            data=viewer.getData().Cohorts.Calibration;
            testCase.verifyEqual(data.OriginalRows,[7;12]);
            testCase.verifyEqual(data.InputRows,[4;2]);
            testCase.verifyEqual(data.SampleIDs,["D";"B"]);
            testCase.verifyEqual(data.ExcludedOriginalRows,[50;90;21]);
            testCase.verifyEqual(data.RawSpectra,X([4 2],:));
        end
        function selectsStableIDsAcrossIndependentCohorts(testCase)
            [model,X,T]=fixture();
            viewer=patworks.plotting.InfluenceExplorer(model,X, ...
                SampleIDs="cal-"+(1:size(X,1)),XTest=T, ...
                TestSampleIDs=["new-C","new-A","new-D","new-B"], ...
                TestOriginalRows=[103 101 104 102]);
            testCase.addTeardown(@() delete(viewer));
            viewer.selectSamples(["new-B","cal-3"]);
            selected=viewer.exportSelected();
            testCase.verifyEqual(selected.SampleIDs,["new-B";"cal-3"]);
            testCase.verifyEqual(selected.Cohort,["test";"calibration"]);
            testCase.verifyEqual(selected.OriginalRows,[102;3]);
            testCase.verifyEqual(selected.RawSpectra,[T(4,:);X(3,:)]);
        end
        function selectsCohortAndOriginalRowsWithoutConfusingLocalPositions(testCase)
            [model,X,T]=fixture();
            viewer=patworks.plotting.InfluenceExplorer(model,X,XTest=T, ...
                TestOriginalRows=[103 101 104 102],TestIncludedRows=[4 2]);
            testCase.addTeardown(@() delete(viewer));
            viewer.selectSamples("test",[101 102]);
            selected=viewer.exportSelected();
            testCase.verifyEqual(selected.InputRows,[2;4]);
            testCase.verifyEqual(selected.RawSpectra,T([2 4],:));
            testCase.verifyError(@() viewer.selectSamples("test",103), ...
                'patworks:plotting:UnknownInfluenceSample');
        end
        function ambiguousCrossCohortIDsRequireExplicitCohort(testCase)
            [model,X,T]=fixture();
            viewer=patworks.plotting.InfluenceExplorer(model,X(1:4,:), ...
                SampleIDs=["A","B","C","D"],XTest=T, ...
                TestSampleIDs=["A","E","F","G"]);
            testCase.addTeardown(@() delete(viewer));
            testCase.verifyError(@() viewer.selectSamples("A"), ...
                'patworks:plotting:AmbiguousInfluenceSample');
            viewer.selectSamples("test",1);
            testCase.verifyEqual(viewer.exportSelected().RawSpectra,T(1,:));
        end
        function rejectsDuplicateOrInvalidIdentityMappings(testCase)
            [model,X]=fixture();
            testCase.verifyError(@() patworks.plotting.InfluenceExplorer( ...
                model,X(1:3,:),OriginalRows=[1 1 2]), ...
                'patworks:plotting:InfluenceRows');
            testCase.verifyError(@() patworks.plotting.InfluenceExplorer( ...
                model,X(1:3,:),SampleIDs=["A","A","B"]), ...
                'patworks:plotting:InfluenceIDs');
            testCase.verifyError(@() patworks.plotting.InfluenceExplorer( ...
                model,X(1:3,:),IncludedRows=[1 4]), ...
                'patworks:plotting:InfluenceRows');
            testCase.verifyError(@() patworks.plotting.InfluenceExplorer( ...
                model,X(1:3,:),SampleIDs=categorical([1 NaN 2])), ...
                'patworks:plotting:InfluenceIDs');
        end
        function failedSelectionLeavesPreviousSelectionIntact(testCase)
            [model,X]=fixture();
            viewer=patworks.plotting.InfluenceExplorer(model,X);
            testCase.addTeardown(@() delete(viewer));
            viewer.selectSamples("calibration",3);
            before=viewer.exportSelected();
            testCase.verifyError(@() viewer.selectSamples("absent"), ...
                'patworks:plotting:UnknownInfluenceSample');
            testCase.verifyEqual(viewer.exportSelected(),before);
        end
        function supportsClearingAndStableDeduplication(testCase)
            [model,X]=fixture();
            viewer=patworks.plotting.InfluenceExplorer(model,X);
            testCase.addTeardown(@() delete(viewer));
            viewer.selectSamples("calibration",[4 2 4]);
            testCase.verifyEqual(viewer.exportSelected().OriginalRows,[4;2]);
            viewer.selectSamples([]);
            testCase.verifyEmpty(viewer.Selection);
            testCase.verifySize(viewer.exportSelected().RawSpectra,[0 size(X,2)]);
        end
        function thresholdConventionCannotBeMixed(testCase)
            [model,X]=fixture();
            limits=struct('Q',2,'T2',9,'Convention',"vendor");
            testCase.verifyError(@() patworks.plotting.InfluenceExplorer( ...
                model,X,Thresholds=limits),'patworks:plotting:InfluenceThresholds');
            testCase.verifyError(@() patworks.plotting.InfluenceExplorer( ...
                model,X,Thresholds=[2 9]),'patworks:plotting:InfluenceThresholds');
        end
        function retainsExplicitThresholdProvenance(testCase)
            [model,X]=fixture();
            limits=struct('Q',2,'T2',9,'Convention',"native");
            viewer=patworks.plotting.InfluenceExplorer(model,X,Thresholds=limits);
            testCase.addTeardown(@() delete(viewer));
            testCase.verifyEqual(viewer.getData().Thresholds,limits);
        end
        function propagatesSelectionAxisWithoutPretendingPCAIsWavelengths(testCase)
            [~,X,y]=pcaPrefixFixture();
            model=patworks.Pipeline({ ...
                patworks.decomposition.PCA(NumComponents=3), ...
                patworks.regression.PLS(NumComponents=2)}).fit(X,y);
            viewer=patworks.plotting.InfluenceExplorer(model,X,Axis=900:10:980);
            testCase.addTeardown(@() delete(viewer));
            viewer.selectSamples("calibration",2);
            selected=viewer.exportSelected();
            testCase.verifyEqual(selected.RawXAxis,900:10:980);
            testCase.verifyEqual(selected.ModelInputXAxis,1:3);
            testCase.verifyTrue(contains(selected.ContributionXAxisLabel,"component"));
            testCase.verifySize(selected.RawSpectra,[1 9]);
            testCase.verifySize(selected.ModelInputSpectra,[1 3]);
        end
        function withoutAnAxisBothPanelsUseOneBasedIndices(testCase)
            [model,X]=fixture();
            viewer=patworks.plotting.InfluenceExplorer(model,X);
            testCase.addTeardown(@() delete(viewer));
            viewer.selectSamples("calibration",2);
            selected=viewer.exportSelected();
            testCase.verifyEqual(selected.RawXAxis,1:9);
            testCase.verifyEqual(selected.ModelInputXAxis,1:9);
            direct=patworks.diagnostics.modelContributions(model,X);
            testCase.verifyEqual(direct.Axis,1:9);
            testCase.verifyEqual(direct.XAxis,1:9);
        end
        function selectedContributionsEqualPredictionAPI(testCase)
            [model,X,T]=fixture();
            viewer=patworks.plotting.InfluenceExplorer(model,X,XTest=T,Axis=900:10:980);
            testCase.addTeardown(@() delete(viewer));
            viewer.selectSamples("test",[4 2]);
            expected=patworks.inspector.modelContributions(model,T([4 2],:),Axis=900:10:980);
            selected=viewer.exportSelected();
            testCase.verifyEqual(selected.QAmplitude,expected.QAmplitude,AbsTol=1e-13);
            testCase.verifyEqual(selected.T2Contributions,expected.T2Contributions,AbsTol=1e-13);
            testCase.verifyEqual(selected.Convention,"native");
        end
        function selectorPrefixKeepsPhysicalContributionCoordinates(testCase)
            [~,X,y]=pcaPrefixFixture();
            model=patworks.Pipeline({ ...
                patworks.preprocessing.IndexSelector(Features=[8 2 5 1]), ...
                patworks.regression.PLS(NumComponents=2)}).fit(X,y);
            viewer=patworks.plotting.InfluenceExplorer(model,X,Axis=900:10:980);
            testCase.addTeardown(@() delete(viewer));
            viewer.selectSamples("calibration",2);
            selected=viewer.exportSelected();
            testCase.verifyEqual(selected.ModelInputXAxis,[900 910 940 970]);
            testCase.verifyEqual(selected.ModelInputSpectra,X(2,[1 2 5 8]));
        end
        function validationIdentityAndNumericIDsAreKeptExact(testCase)
            [model,X,T]=fixture();
            ids=[1e14+1,1e14+2,1e14+3,1e14+4];
            viewer=patworks.plotting.InfluenceExplorer(model,X, ...
                XValidation=T,ValidationSampleIDs=ids,ValidationOriginalRows=[88 72 31 45]);
            testCase.addTeardown(@() delete(viewer));
            viewer.selectSamples(ids([4 1]));
            selected=viewer.exportSelected();
            testCase.verifyEqual(selected.Cohort,["validation";"validation"]);
            testCase.verifyEqual(selected.OriginalRows,[45;88]);
            testCase.verifyEqual(selected.SampleIDs,compose("%.17g",ids([4 1]).'));
        end
        function defaultIDsRetainDistinctLargeOriginalRows(testCase)
            [model,X]=fixture();
            original=1e14+[1;2;3];
            viewer=patworks.plotting.InfluenceExplorer(model,X(1:3,:),OriginalRows=original);
            testCase.addTeardown(@() delete(viewer));
            ids=viewer.getData().Cohorts.Calibration.SampleIDs;
            testCase.verifyNumElements(unique(ids),3);
            testCase.verifyEqual(ids,"calibration:"+compose("%.17g",original));
            viewer.selectSamples(ids(3));
            testCase.verifyEqual(viewer.exportSelected().OriginalRows,original(3));
        end
        function constructionAndSelectionPreserveRandomStream(testCase)
            [model,X]=fixture();
            previous=rng;
            viewer=patworks.plotting.InfluenceExplorer(model,X);
            testCase.addTeardown(@() delete(viewer));
            viewer.selectSamples("calibration",[5 2]);
            testCase.verifyEqual(rng,previous);
        end
        function rejectsUnfittedModels(testCase)
            testCase.verifyError(@() patworks.plotting.InfluenceExplorer( ...
                patworks.decomposition.PCA(),ones(4,3)), ...
                'patworks:estimator:NotFitted');
        end
    end
    methods (Test,TestTags={'Graphics'})
        function closingFigureCanReleaseItsViewer(testCase)
            [model,X]=fixture();
            viewer=patworks.plotting.InfluenceExplorer(model,X);
            f=viewer.show(Visible="off");
            f.CloseRequestFcn=@(~,~)delete(viewer);
            testCase.addTeardown(@()delete(f(isgraphics(f))));
            testCase.verifyWarningFree(@()close(f));
            testCase.verifyFalse(isgraphics(f));
        end
        function showsFourLinkedAxesAndExportsSameFigure(testCase)
            [model,X,T]=fixture();
            viewer=patworks.plotting.InfluenceExplorer(model,X,XTest=T);
            testCase.addTeardown(@() delete(viewer));
            [fig,ax]=viewer.show(Visible="off");
            viewer.selectSamples("test",4);
            exported=viewer.exportSelected();
            testCase.verifyNumElements(ax,4);
            testCase.verifyEqual(exported.Figure,fig);
            testCase.verifyNumElements(findobj(ax(3),'Tag','InfluenceSelectedQ'),1);
            testCase.verifyEqual(string(ax(1).XLabel.String),"Q residual (native)");
            testCase.verifyEqual(string(ax(1).YLabel.String),"Hotelling T² (native)");
        end
        function clickUsesActualPointMappingAfterExclusionAndReordering(testCase)
            [model,X,T]=fixture();
            viewer=patworks.plotting.InfluenceExplorer(model,X,XTest=T, ...
                TestOriginalRows=[103 101 104 102],TestIncludedRows=[4 2]);
            testCase.addTeardown(@() delete(viewer));
            [~,ax]=viewer.show(Visible="off");
            points=findobj(ax(1),'Tag','InfluenceTest');
            callback=points.ButtonDownFcn;
            callback(points,struct('DataIndex',2));
            testCase.verifyEqual(viewer.exportSelected().OriginalRows,101);
            testCase.verifyEqual(viewer.exportSelected().RawSpectra,T(2,:));
        end
        function intersectionClickSelectsNearestVisiblePoint(testCase)
            [model,X,T]=fixture();
            viewer=patworks.plotting.InfluenceExplorer(model,X,XTest=T);
            testCase.addTeardown(@() delete(viewer));
            [~,ax]=viewer.show(Visible="off");
            points=findobj(ax(1),'Tag','InfluenceTest');
            callback=points.ButtonDownFcn;
            callback(points,struct('IntersectionPoint',[points.XData(3) points.YData(3) 0]));
            testCase.verifyEqual(viewer.exportSelected().OriginalRows,3);
        end
        function rendersWithoutDeletingCallerGraphicsOrChangingHoldAndLabels(testCase)
            [model,X]=fixture();
            fig=figure('Visible','off');
            testCase.addTeardown(@() close(fig));
            layout=tiledlayout(fig,2,2);
            ax=[nexttile(layout),nexttile(layout),nexttile(layout),nexttile(layout)];
            callerLine=plot(ax(2),[1 2],[5 6]); xlabel(ax(2),'Caller coordinate');
            hold(ax(3),'on');
            viewer=patworks.plotting.InfluenceExplorer(model,X);
            testCase.addTeardown(@() delete(viewer));
            [actualFig,actualAxes]=viewer.render(ax);
            viewer.selectSamples("calibration",[3 4]);
            testCase.verifyEqual(actualFig,fig);
            testCase.verifyEqual(actualAxes,ax);
            testCase.verifyTrue(isgraphics(callerLine));
            testCase.verifyFalse(ishold(ax(2)));
            testCase.verifyTrue(ishold(ax(3)));
            testCase.verifyEqual(string(ax(2).XLabel.String),"Caller coordinate");
            viewer.closeFigures();
            testCase.verifyTrue(isgraphics(fig));
        end
        function signedAndSquaredViewsHaveExplicitConsistentValues(testCase)
            [model,X]=fixture();
            viewer=patworks.plotting.InfluenceExplorer(model,X,ContributionMode="signed");
            testCase.addTeardown(@() delete(viewer));
            [~,ax]=viewer.show(Visible="off");
            viewer.selectSamples("calibration",3);
            line=findobj(ax(3),'Tag','InfluenceSelectedQ');
            testCase.verifyEqual(line.YData,viewer.exportSelected().QAmplitude);
            viewer.setContributionMode("squared");
            line=findobj(ax(3),'Tag','InfluenceSelectedQ');
            testCase.verifyEqual(line.YData,viewer.exportSelected().QContributions);
            testCase.verifyTrue(contains(string(ax(3).YLabel.String),"Squared"));
        end
        function continuousColorsUseBundledViridis(testCase)
            [model,X]=fixture();
            viewer=patworks.plotting.InfluenceExplorer(model,X,ColorBy=(1:size(X,1)).');
            testCase.addTeardown(@() delete(viewer));
            [~,ax]=viewer.show(Visible="off");
            map=patworks.plotting.internal.colorMap('viridis');
            testCase.verifyEqual(colormap(ax(1)),map,AbsTol=0);
        end
        function onlyOwnedFiguresAreClosed(testCase)
            [model,X]=fixture();
            unrelated=figure('Visible','off');
            testCase.addTeardown(@() close(unrelated));
            viewer=patworks.plotting.InfluenceExplorer(model,X);
            testCase.addTeardown(@() delete(viewer));
            fig=viewer.show(Visible="off");
            viewer.closeFigures();
            testCase.verifyFalse(isgraphics(fig));
            testCase.verifyTrue(isgraphics(unrelated));
        end
        function shiftClickTogglesSelectionWithoutLosingSourceMapping(testCase)
            [model,X,T]=fixture();
            viewer=patworks.plotting.InfluenceExplorer(model,X,XTest=T, ...
                TestOriginalRows=[73 25 92 14],TestIncludedRows=[4 2]);
            testCase.addTeardown(@() delete(viewer));
            [~,ax]=viewer.show(Visible="off");
            points=findobj(ax(1),'Tag','InfluenceTest');
            callback=points.ButtonDownFcn;
            callback(points,struct('DataIndex',2,'SelectionType',"extend"));
            callback(points,struct('DataIndex',1,'SelectionType',"extend"));
            testCase.verifyEqual(viewer.exportSelected().OriginalRows,[25;14]);
            callback(points,struct('DataIndex',2,'SelectionType',"extend"));
            testCase.verifyEqual(viewer.exportSelected().OriginalRows,14);
        end
        function allExcludedCohortCanStillShowExternalSamples(testCase)
            [model,X,T]=fixture();
            viewer=patworks.plotting.InfluenceExplorer(model,X, ...
                IncludedRows=false(size(X,1),1),XTest=T);
            testCase.addTeardown(@() delete(viewer));
            [~,ax]=viewer.show(Visible="off");
            viewer.selectSamples("test",4);
            testCase.verifyEmpty(viewer.getData().Cohorts.Calibration.OriginalRows);
            testCase.verifyNumElements(findobj(ax(1),'Tag','InfluenceTest'),1);
            testCase.verifyEqual(viewer.exportSelected().RawSpectra,T(4,:));
        end
        function categoricalColorsAreExplainedInTheOverviewLegend(testCase)
            [model,X]=fixture();
            labels=repmat(["batch A";"batch B"],size(X,1)/2,1);
            viewer=patworks.plotting.InfluenceExplorer(model,X,ColorBy=labels);
            testCase.addTeardown(@() delete(viewer));
            [~,ax]=viewer.show(Visible="off");
            legendLabels=string(ax(1).Legend.String);
            testCase.verifyTrue(all(ismember(["batch A","batch B"],legendLabels)));
        end
        function repeatedRenderingKeepsAutomaticModeLabelsAccurate(testCase)
            [model,X]=fixture();
            viewer=patworks.plotting.InfluenceExplorer(model,X);
            testCase.addTeardown(@() delete(viewer));
            [~,ax]=viewer.show(Visible="off");
            viewer.render(ax);
            viewer.selectSamples("calibration",3);
            viewer.setContributionMode("signed");
            testCase.verifyEqual(string(ax(3).YLabel.String),"Signed Q amplitude");
            testCase.verifyEqual(string(ax(4).YLabel.String),"Signed T2 amplitude");
        end
    end
end
function [model,X,T]=fixture()
    rows=(1:32).';
    X=sin(rows*(1:9)/11)+cos(rows*(1:9)/17)+.02*sin(rows.^2*(1:9)/13);
    model=patworks.decomposition.PCA(NumComponents=3).fit(X);
    T=X([3 8 13 18],:)+.03*cos((1:4).'*(1:9));
    T(4,5)=T(4,5)+2;
end
function [model,X,y]=pcaPrefixFixture()
    [model,X]=fixture();
    y=2*X(:,2)-X(:,7);
end
