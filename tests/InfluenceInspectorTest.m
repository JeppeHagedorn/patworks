classdef InfluenceInspectorTest < matlab.unittest.TestCase
    %InfluenceInspectorTest - Open linked inspection from native inspectors
    methods (TestClassSetup)
        function addProject(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test,TestTags={'Graphics'})
        function plsInspectorForwardsRetainedCohortsAndOwnsFigure(testCase)
            [X,y]=data(); model=fit(patworks.regression.PLS(NumComponents=2),X,y);
            inspector=patworks.inspector.PLSInspector(model,X,y,XTest=X(1:4,:),YTest=y(1:4));
            unrelated=figure('Visible','off'); testCase.addTeardown(@() close(unrelated));
            [fig,ax,viewer]=inspector.createInfluenceExplorer(Visible='off',ColorBy='y');
            testCase.addTeardown(@() delete(viewer));
            testCase.verifyNumElements(ax,4);
            testCase.verifyEqual(viewer.getData().Cohorts.Test.RawSpectra,X(1:4,:));
            testCase.verifyEmpty(viewer.getData().Thresholds);
            inspector.closeFigures();
            testCase.verifyFalse(isgraphics(fig)); testCase.verifyTrue(isgraphics(unrelated));
        end
        function pcaInspectorSupportsUnlabelledExternalSpectra(testCase)
            [X,~]=data(); model=fit(patworks.decomposition.PCA(NumComponents=2),X);
            inspector=patworks.inspector.PCAInspector(model,X,XTest=X(1:4,:));
            [~,~,viewer]=inspector.createInfluenceExplorer(Visible='off',ColorBy='sample_index');
            testCase.addTeardown(@() delete(viewer));
            viewer.selectSamples('test',3);
            selected=viewer.exportSelected();
            testCase.verifyEqual(selected.RawSpectra,X(3,:));
            testCase.verifyEqual(selected.OriginalRows,3);
        end
        function explicitOriginalRowsAndExclusionsRemainInspectable(testCase)
            [X,y]=data(); model=fit(patworks.regression.PLS(NumComponents=2),X,y);
            inspector=patworks.inspector.PLSInspector(model,X,y,XAxis=100:100:600);
            [~,~,viewer]=inspector.createInfluenceExplorer(Visible='off', ...
                OriginalRows=(101:132).',IncludedRows=[4 2],SampleIDs="sample"+(1:32));
            testCase.addTeardown(@() delete(viewer));
            cohort=viewer.getData().Cohorts.Calibration;
            testCase.verifyEqual(cohort.OriginalRows,[104;102]);
            testCase.verifyEqual(cohort.RawXAxis,100:100:600);
            testCase.verifyEqual(cohort.SampleIDs,["sample4";"sample2"]);
        end
        function externalCohortsCanBeExplicitlyHidden(testCase)
            [X,y]=data(); model=fit(patworks.regression.PLS(NumComponents=2),X,y);
            inspector=patworks.inspector.PLSInspector(model,X,y,XTest=X(1:4,:),YTest=y(1:4));
            [~,~,viewer]=inspector.createInfluenceExplorer(Visible='off',IncludeTest=false);
            testCase.addTeardown(@() delete(viewer));
            testCase.verifyEmpty(viewer.getData().Cohorts.Test);
            testCase.verifyEqual(model.XMean,inspector.Model.XMean);
        end
        function cellStringIDsAndCategoriesDoNotExpandTheOptionsStruct(testCase)
            [X,~]=data(); model=fit(patworks.decomposition.PCA(NumComponents=2),X);
            labels=repmat({'A';'B'},16,1);
            inspector=patworks.inspector.PCAInspector(model,X,labels);
            ids=cellstr("source-"+(1:32));
            [~,~,viewer]=inspector.createInfluenceExplorer(Visible='off', ...
                SampleIDs=ids,ColorBy='y');
            testCase.addTeardown(@() delete(viewer));
            testCase.verifyEqual(viewer.getData().Cohorts.Calibration.SampleIDs,string(ids(:)));
        end
    end
end
function [X,y]=data()
    rows=(1:32).'; X=cos(rows*(1:6)/11); y=2*X(:,1)-X(:,4);
end
