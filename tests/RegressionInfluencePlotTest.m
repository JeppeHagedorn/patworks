classdef RegressionInfluencePlotTest < matlab.unittest.TestCase
    %RegressionInfluencePlotTest - Verify regression influence interactions
    methods (TestClassSetup)
        function addProject(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test)
        function fullDesignMatchesIndependentCookEquation(testCase)
            [model,X,Y]=fixture();
            viewer=patworks.plotting.RegressionInfluencePlot(model,X,Y);
            testCase.addTeardown(@() delete(viewer));
            viewer.selectSamples("calibration",[7 2]);
            selected=viewer.exportSelected();
            design=[ones(size(X,1),1),X];
            [Q,~]=qr(design,0); leverage=sum(Q.^2,2);
            residual=Y-design*(design\Y);
            variance=sum(residual.^2,1)/(size(X,1)-size(design,2));
            expected=residual(:,1).^2.*leverage./ ...
                (size(design,2)*variance(1)*(1-leverage).^2);
            testCase.verifyEqual(selected.CooksDistance,expected([7 2]),AbsTol=2e-11);
            testCase.verifyEqual(selected.Leverage,leverage([7 2]),AbsTol=2e-13);
            testCase.verifyEqual(selected.Threshold,repmat(4/size(X,1),2,1));
            testCase.verifyEqual(selected.Method,repmat("conditional",2,1));
        end

        function observedResponseChangesValuesWithoutChangingIdentity(testCase)
            [model,X,Y]=fixture();
            viewer=patworks.plotting.RegressionInfluencePlot(model,X,Y, ...
                SampleIDs=repmat("duplicate",size(X,1),1),OriginalRows=100+(1:size(X,1)).');
            testCase.addTeardown(@() delete(viewer));
            viewer.selectSamples("calibration",[105 109]); before=viewer.Selection;
            viewer.setResponse(uint8(2)); data=viewer.getData(); selected=viewer.exportSelected();
            testCase.verifyEqual(viewer.Selection,before);
            testCase.verifyEqual(selected.Response,[2;2]);
            testCase.verifyEqual(selected.CooksDistance,data.CooksDistance([5 9],2,1));
            testCase.verifyEqual(selected.Prediction,data.Predictions([5 9],2,1));
            testCase.verifyError(@() viewer.selectSamples("duplicate"), ...
                'patworks:plotting:AmbiguousDiagnosticSample');
        end

        function pcrComponentSelectionPreservesRowsAndUsesRequestedOrder(testCase)
            [~,X,Y]=fixture();
            model=patworks.regression.PCR(NumComponents=2,NJobs=1).fit(X,Y);
            viewer=patworks.plotting.RegressionInfluencePlot(model,X,Y,Components=[2 1]);
            testCase.addTeardown(@() delete(viewer));
            viewer.selectSamples("calibration",[8 2]); viewer.setComponent(1);
            selected=viewer.exportSelected(); data=viewer.getData();
            testCase.verifyEqual(selected.Component,[1;1]);
            testCase.verifyEqual(selected.OriginalRow,[8;2]);
            testCase.verifyEqual(selected.CooksDistance,data.CooksDistance([8 2],1,2));
        end

        function rejectsExternalCohortsAndUnknownResponse(testCase)
            [model,X,Y]=fixture();
            viewer=patworks.plotting.RegressionInfluencePlot(model,X,Y);
            testCase.addTeardown(@() delete(viewer));
            testCase.verifyEqual(unique(viewer.getSampleMap().Cohort),"calibration");
            testCase.verifyError(@() viewer.selectSamples("test",1), ...
                'patworks:plotting:UnknownDiagnosticSample');
            testCase.verifyError(@() viewer.setResponse(3),'patworks:plotting:DiagnosticResponse');
            testCase.verifyError(@() patworks.plotting.RegressionInfluencePlot(model,X,Y,Response=3), ...
                'patworks:plotting:DiagnosticResponse');
        end

        function refitOptionsAndSampleMetadataReachNumericalSnapshot(testCase)
            [model,X,Y]=fixture();
            sample=struct('SampleIDs',"row-"+(1:size(X,1)).');
            viewer=patworks.plotting.RegressionInfluencePlot(model,X,Y, ...
                Method="refit",NJobs=1,SampleMetadata=sample);
            testCase.addTeardown(@() delete(viewer));
            viewer.selectSamples("row-4"); data=viewer.getData();
            testCase.verifyEqual(string(data.Method),"refit");
            testCase.verifyEqual(viewer.exportSelected().OriginalRow,4);
            testCase.verifyEqual(viewer.exportSelected().Method,"refit");
        end
    end
    methods (Test,TestTags={'Graphics'})
        function floatSampleIDsStayOneVector(testCase)
            % Floating-point IDs become one string vector, whether they are
            % given as SampleIDs or in the per-sample metadata.
            [model,X,Y]=fixture(); n=size(X,1);
            expected=string((101:100+n).')+".5";
            viewer=patworks.plotting.RegressionInfluencePlot(model,X,Y,SampleIDs=100.5+(1:n).');
            testCase.addTeardown(@() delete(viewer));
            [~,ax]=viewer.show(Visible="off");
            testCase.verifyEqual(viewer.getSampleMap().SampleID,expected);
            point=findobj(ax(2),'Tag','RegressionInfluenceCalibrationPanel2');
            testCase.verifySize(point.UserData,[1 1]);
            testCase.verifyEqual(point.UserData.SampleIDs,expected);
            viewer.selectSamples(103.5);
            testCase.verifyEqual(viewer.exportSelected().OriginalRow,3);
            fromMetadata=patworks.plotting.RegressionInfluencePlot(model,X,Y, ...
                SampleMetadata=struct('SampleIDs',100.5+(1:n).'));
            testCase.addTeardown(@() delete(fromMetadata));
            testCase.verifyEqual(fromMetadata.getSampleMap().SampleID,expected);
        end

        function perfectFitDisplaysExplicitUndefinedInfluence(testCase)
            [~,X,~]=fixture(); Y=2+X*[1.2;-.4;.7];
            model=patworks.regression.MLR(NJobs=1).fit(X,Y);
            viewer=patworks.plotting.RegressionInfluencePlot(model,X,Y);
            testCase.addTeardown(@() delete(viewer));
            [~,ax]=viewer.show(Visible="off");
            note=findobj(ax(1),'Tag','RegressionInfluenceUndefined');
            viewer.selectSamples("calibration",4);
            testCase.verifyTrue(contains(string(note.String),'zero residual variance'));
            testCase.verifyFalse(viewer.exportSelected().Defined);
            testCase.verifyTrue(isnan(viewer.exportSelected().CooksDistance));
        end

        function responseDropdownAndClicksExposeCorrectObservations(testCase)
            [model,X,Y]=fixture();
            viewer=patworks.plotting.RegressionInfluencePlot(model,X,Y, ...
                OriginalRows=200+(1:size(X,1)).');
            testCase.addTeardown(@() delete(viewer));
            [fig,ax]=viewer.show(Visible="off");
            selector=findobj(fig,'Tag','RegressionInfluenceResponseSelector');
            selector.Value=2; callback=selector.Callback; callback(selector,[]);
            point=findobj(ax(2),'Tag','RegressionInfluenceCalibrationPanel2');
            click=point.ButtonDownFcn;
            click(point,struct('DataIndex',6,'SelectionType','normal'));
            selected=viewer.exportSelected(); data=viewer.getData();
            testCase.verifyEqual(selected.Response,2);
            testCase.verifyEqual(selected.OriginalRow,206);
            testCase.verifyEqual(point.YData(:),data.Residuals(:,2,1));
            testCase.verifyEqual(selected.Residual,data.Residuals(6,2,1));
        end

        function suppliedAxesAndExplicitColorsRemainOwnedByCaller(testCase)
            [model,X,Y]=fixture();
            colors=[.8 .15 .4;.1 .5 .7;.6 .5 .1];
            viewer=patworks.plotting.RegressionInfluencePlot(model,X,Y,Colors=colors);
            testCase.addTeardown(@() delete(viewer));
            fig=figure('Visible','off'); testCase.addTeardown(@() closeValid(fig));
            layout=tiledlayout(fig,1,2); ax=[nexttile(layout),nexttile(layout)];
            line=plot(ax(1),[1 2],[.2 .3]); ylabel(ax(2),'Caller residual');
            viewer.render(ax); viewer.setResponse(2);
            point=findobj(ax(1),'Tag','RegressionInfluenceCalibrationPanel1');
            testCase.verifyEqual(point.CData,colors(1,:));
            testCase.verifyTrue(isgraphics(line));
            testCase.verifyEqual(string(ax(2).YLabel.String),"Caller residual");
            testCase.verifyFalse(ishold(ax(1)));
            viewer.closeFigures(); testCase.verifyTrue(isgraphics(fig));
        end

        function opensOnTheLastCountWithDefinedValues(testCase)
            % The third variable is minus the sum of the others: rank 2, so
            % a PLS of 3 components has nothing defined for the third count.
            testCase.applyFixture(matlab.unittest.fixtures.SuppressedWarningsFixture( ...
                'patworks:regression:UnstableComponents'));
            [~,X,Y]=fixture();
            X(:,3)=-(X(:,1)+X(:,2));
            model=patworks.regression.PLS(NumComponents=3).fit(X,Y(:,1));
            testCase.assertEqual(double(model.MaxStableComponents),2);
            viewer=patworks.plotting.RegressionInfluencePlot(model,X,Y(:,1));
            testCase.addTeardown(@() delete(viewer));
            testCase.verifyEqual(viewer.Components,1:3);
            testCase.verifyEqual(viewer.Component,2);
            latent=patworks.plotting.LatentDiagnosticsPlot(model,X);
            testCase.addTeardown(@() delete(latent));
            testCase.verifyEqual(latent.Components,1:2);
            testCase.verifyEqual(latent.Component,2);
            chosen=patworks.plotting.RegressionInfluencePlot(model,X,Y(:,1),InitialComponent=1);
            testCase.addTeardown(@() delete(chosen));
            testCase.verifyEqual(chosen.Component,1);
        end

        function heuristicLineAndConditionalDefinitionAreExplicit(testCase)
            [model,X,Y]=fixture();
            viewer=patworks.plotting.RegressionInfluencePlot(model,X,Y);
            testCase.addTeardown(@() delete(viewer));
            [~,ax]=viewer.show(Visible="off");
            line=findall(ax(1),'Tag','RegressionInfluenceThreshold');
            testCase.verifyEqual(line.Value,4/size(X,1));
            palette=patworks.plotting.internal.colorMap('tab10');
            testCase.verifyEqual(line.Color,palette(4,:));
            testCase.verifyTrue(contains(string(line.Label),'heuristic'));
            testCase.verifyTrue(contains(string(ax(1).Title.String),'Conditional'));
        end
    end
end

function [model,X,Y]=fixture()
    t=(1:24).';
    X=[sin(t/3),cos(t/5),sin(t.^2/29)];
    Y=[2+X*[1.2;-.4;.7]+.15*cos(t*1.7), ...
        -3+X*[-.4;1.7;.2]+.08*sin(t*2.3)];
    model=patworks.regression.MLR(NJobs=1).fit(X,Y);
end

function closeValid(fig)
    if isgraphics(fig,'figure'), close(fig); end
end
