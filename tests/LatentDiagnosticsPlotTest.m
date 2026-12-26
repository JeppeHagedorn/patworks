classdef LatentDiagnosticsPlotTest < matlab.unittest.TestCase
    %LatentDiagnosticsPlotTest - Verify component and stable sample linking
    methods (TestClassSetup)
        function addProject(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test)
        function retainsCumulativeGeometryWithoutRefitting(testCase)
            [model,X,T]=fixture();
            viewer=patworks.plotting.LatentDiagnosticsPlot(model,X,XTest=T);
            testCase.addTeardown(@() delete(viewer));
            data=viewer.getData();
            centered=T-model.Mean;
            scores=centered*model.XLoadings(:,1:2);
            expectedQ=sum((centered-scores*model.XLoadings(:,1:2).').^2,2);
            expectedT2=sum(scores.^2./reshape(model.ExplainedVariance(1:2),1,[]),2);
            column=find(data.Components==2);
            testCase.verifyEqual(data.Test.Q(:,column),expectedQ,AbsTol=2e-12);
            testCase.verifyEqual(data.Test.T2(:,column),expectedT2,AbsTol=2e-12);
            testCase.verifyEqual(viewer.Component,3);
            testCase.verifyEmpty(viewer.Selection);
            testCase.verifyEqual(model.Mean,mean(X,1),AbsTol=2e-15);
        end

        function mapPreservesNoncontiguousRowsAndMetadataIDs(testCase)
            [model,X,T]=fixture();
            viewer=patworks.plotting.LatentDiagnosticsPlot(model,X, ...
                Metadata=struct('SampleIDs',"C"+(1:size(X,1)).'), ...
                XTest=T,TestSampleIDs=["B";"A";"B";"D"], ...
                TestOriginalRows=[90;17;61;8]);
            testCase.addTeardown(@() delete(viewer));
            map=viewer.getSampleMap();
            heldout=map(map.Cohort=="test",:);
            testCase.verifyEqual(heldout.SampleID,["B";"A";"B";"D"]);
            testCase.verifyEqual(heldout.OriginalRow,[90;17;61;8]);
            testCase.verifyEqual(heldout.InputRow,(1:4).');
            testCase.verifyEqual(map.SampleID(1),"C1");
        end

        function repeatedIDsRequireRowsWithinAndAcrossCohorts(testCase)
            [model,X,T]=fixture();
            ids="C"+(1:size(X,1)).'; ids(1:2)="same";
            viewer=patworks.plotting.LatentDiagnosticsPlot(model,X,SampleIDs=ids, ...
                XTest=T,TestSampleIDs=["same";"T2";"T3";"T4"], ...
                TestOriginalRows=[90;17;61;8]);
            testCase.addTeardown(@() delete(viewer));
            testCase.verifyError(@() viewer.selectSamples("same"), ...
                'patworks:plotting:AmbiguousDiagnosticSample');
            viewer.selectSamples("test",90);
            selected=viewer.exportSelected();
            testCase.verifyEqual(selected.SampleID,"same");
            testCase.verifyEqual(selected.Cohort,"test");
            testCase.verifyEqual(selected.OriginalRow,90);
        end

        function atomicMixedSelectionDeduplicatesInRequestedOrder(testCase)
            [model,X,T]=fixture();
            viewer=patworks.plotting.LatentDiagnosticsPlot(model,X,XTest=T, ...
                TestOriginalRows=[90;17;61;8]);
            testCase.addTeardown(@() delete(viewer));
            entries=struct('Cohort',{"test","calibration","test"},'OriginalRow',{61,4,61});
            viewer.selectSamples(entries);
            selected=viewer.exportSelected();
            testCase.verifyEqual(selected.Cohort,["test";"calibration"]);
            testCase.verifyEqual(selected.OriginalRow,[61;4]);
            testCase.verifyEqual(selected.CohortRow,[3;4]);
            viewer.selectSamples(struct('Cohort',{},'OriginalRow',{}));
            testCase.verifyEmpty(viewer.exportSelected());
        end

        function selectionSurvivesComponentAndTracksCurrentValues(testCase)
            [model,X,T]=fixture();
            viewer=patworks.plotting.LatentDiagnosticsPlot(model,X,XTest=T,Components=[3 1 2]);
            testCase.addTeardown(@() delete(viewer));
            viewer.selectSamples("test",3);
            before=viewer.Selection;
            viewer.setComponent(uint8(1));
            data=viewer.getData(); selected=viewer.exportSelected();
            testCase.verifyEqual(viewer.Selection,before);
            testCase.verifyEqual(selected.Component,1);
            testCase.verifyEqual(selected.Q,data.Test.Q(3,2));
            testCase.verifyEqual(selected.T2,data.Test.T2(3,2));
            testCase.verifyEqual(selected.QLimit,data.QLimit(2));
        end

        function exportsCurrentSelectedTableWithoutCreatingFigures(testCase)
            [model,X]=fixture();
            viewer=patworks.plotting.LatentDiagnosticsPlot(model,X);
            testCase.addTeardown(@() delete(viewer));
            viewer.selectSamples("calibration",[7 2]);
            file=string(tempname)+".csv";
            testCase.addTeardown(@() removeFile(file));
            before=findall(groot,'Type','figure');
            selected=viewer.exportSelected(file);
            loaded=readtable(file);
            testCase.verifyEqual(loaded.OriginalRow,selected.OriginalRow);
            testCase.verifyEqual(loaded.Q,selected.Q,AbsTol=1e-12);
            testCase.verifyEqual(findall(groot,'Type','figure'),before);
        end

        function invalidSelectionIsAtomicAndMappingsAreValidated(testCase)
            [model,X]=fixture();
            viewer=patworks.plotting.LatentDiagnosticsPlot(model,X);
            testCase.addTeardown(@() delete(viewer));
            viewer.selectSamples("calibration",2);
            testCase.verifyError(@() viewer.selectSamples("calibration",[3 900]), ...
                'patworks:plotting:UnknownDiagnosticSample');
            testCase.verifyEqual(viewer.exportSelected().OriginalRow,2);
            testCase.verifyError(@() viewer.setComponent(99), ...
                'patworks:plotting:DiagnosticComponent');
            testCase.verifyError(@() patworks.plotting.LatentDiagnosticsPlot(model,X, ...
                OriginalRows=ones(size(X,1),1)),'patworks:plotting:DiagnosticRows');
        end

        function cohortAliasesRetainCanonicalKeys(testCase)
            [model,X,T]=fixture();
            viewer=patworks.plotting.LatentDiagnosticsPlot(model,X,XValidation=T);
            testCase.addTeardown(@() delete(viewer));
            viewer.selectSamples("train",4);
            testCase.verifyEqual(viewer.exportSelected().Cohort,"calibration");
            viewer.selectSamples("val",2);
            testCase.verifyEqual(viewer.exportSelected().Cohort,"validation");
        end
    end
    methods (Test,TestTags={'Graphics'})
        function floatSampleIDsStayOneVector(testCase)
            % Floating-point IDs become one string vector per cohort, in the
            % sample map and in the data of the drawn points.
            [model,X,T]=fixture(); n=size(X,1);
            viewer=patworks.plotting.LatentDiagnosticsPlot(model,X, ...
                SampleIDs=100.5+(1:n).',XTest=T,TestSampleIDs=[0.25;7;8.75;1000000.5]);
            testCase.addTeardown(@() delete(viewer));
            [~,ax]=viewer.show(Visible="off");
            calibration=string((101:100+n).')+".5";
            heldout=["0.25";"7";"8.75";"1000000.5"];
            testCase.verifyEqual(viewer.getSampleMap().SampleID,[calibration;heldout]);
            point=findobj(ax(1),'Tag','LatentDiagnosticsTestPanel1');
            testCase.verifySize(point.UserData,[1 1]);
            testCase.verifyEqual(point.UserData.SampleIDs,heldout);
            viewer.selectSamples(103.5);
            testCase.verifyEqual(viewer.exportSelected().OriginalRow,3);
        end

        function drawsAllCohortsAndCalibratedLimitsAtSelectedCount(testCase)
            [model,X,T]=fixture();
            viewer=patworks.plotting.LatentDiagnosticsPlot(model,X,XTest=T,XValidation=T+.1);
            testCase.addTeardown(@() delete(viewer));
            [~,ax]=viewer.show(Visible="off");
            viewer.setComponent(1);
            data=viewer.getData();
            point=findobj(ax(1),'Tag','LatentDiagnosticsTestPanel1');
            q=findobj(ax(2),'Tag','LatentDiagnosticsValidationPanel2');
            limit=findall(ax(1),'Tag','LatentDiagnosticsQLimit');
            testCase.verifyEqual(point.XData(:),data.Test.T2(:,1));
            testCase.verifyEqual(point.YData(:),data.Test.Q(:,1));
            testCase.verifyEqual(q.XData(:),(1:4).');
            testCase.verifyEqual(limit.Value,data.QLimit(1));
            palette=patworks.plotting.internal.colorMap('tab10');
            testCase.verifyEqual(limit.Color,palette(4,:));
            testCase.verifyTrue(patworks.plotting.isDisplayable(viewer));
        end

        function clickAndShiftClickUseDisplayedRowMapping(testCase)
            [model,X,T]=fixture();
            viewer=patworks.plotting.LatentDiagnosticsPlot(model,X,XTest=T, ...
                TestSampleIDs=["dup";"dup";"other";"last"], ...
                TestOriginalRows=[90;17;61;8]);
            testCase.addTeardown(@() delete(viewer));
            [~,ax]=viewer.show(Visible="off");
            point=findobj(ax(1),'Tag','LatentDiagnosticsTestPanel1');
            callback=point.ButtonDownFcn;
            callback(point,struct('DataIndex',2,'SelectionType','normal'));
            callback(point,struct('DataIndex',1,'SelectionType','extend'));
            testCase.verifyEqual(viewer.exportSelected().OriginalRow,[17;90]);
            callback(point,struct('DataIndex',2,'SelectionType','extend'));
            testCase.verifyEqual(viewer.exportSelected().OriginalRow,90);
        end

        function keyboardAndDropdownOperateActualComponentCounts(testCase)
            [model,X]=fixture();
            viewer=patworks.plotting.LatentDiagnosticsPlot(model,X,Components=[1 3]);
            testCase.addTeardown(@() delete(viewer));
            [fig,~]=viewer.show(Visible="off");
            callback=fig.WindowKeyPressFcn;
            callback(fig,struct('Key','home'));
            testCase.verifyEqual(viewer.Component,1);
            callback(fig,struct('Key','rightarrow'));
            testCase.verifyEqual(viewer.Component,3);
            selector=findobj(fig,'Tag','LatentDiagnosticsComponentSelector');
            selector.Value=1; choose=selector.Callback; choose(selector,[]);
            testCase.verifyEqual(viewer.Component,1);
        end

        function preservesCallerAxesPaletteGraphicsLabelsAndHold(testCase)
            [model,X]=fixture();
            viewer=patworks.plotting.LatentDiagnosticsPlot(model,X);
            testCase.addTeardown(@() delete(viewer));
            fig=figure('Visible','off'); testCase.addTeardown(@() closeValid(fig));
            layout=tiledlayout(fig,1,3); ax=[nexttile(layout),nexttile(layout),nexttile(layout)];
            palette=[.7 .2 .3;.1 .7 .4;.2 .3 .8];
            ax(1).ColorOrder=palette; xlabel(ax(1),'Caller X');
            old=plot(ax(2),[1 2],[4 5],'Color',[.4 .2 .7]);
            hold(ax(3),'on');
            callback=@(~,~) []; fig.WindowKeyPressFcn=callback;
            viewer.render(ax); viewer.setComponent(1);
            point=findobj(ax(1),'Tag','LatentDiagnosticsCalibrationPanel1');
            testCase.verifyEqual(point.CData,palette(1,:));
            testCase.verifyEqual(ax(1).ColorOrder,palette);
            testCase.verifyEqual(string(ax(1).XLabel.String),"Caller X");
            testCase.verifyTrue(isgraphics(old));
            testCase.verifyFalse(ishold(ax(2))); testCase.verifyTrue(ishold(ax(3)));
            testCase.verifyEqual(fig.WindowKeyPressFcn,callback);
            viewer.closeFigures(); testCase.verifyTrue(isgraphics(fig));
        end

        function closesOwnedFiguresAndPreservesUnrelatedFigures(testCase)
            [model,X]=fixture();
            viewer=patworks.plotting.LatentDiagnosticsPlot(model,X);
            testCase.addTeardown(@() delete(viewer));
            unrelated=figure('Visible','off'); testCase.addTeardown(@() closeValid(unrelated));
            [fig,~]=viewer.show(Visible="off");
            viewer.closeFigures();
            testCase.verifyFalse(isgraphics(fig));
            testCase.verifyTrue(isgraphics(unrelated));
        end

        function repeatedShowKeepsOneActiveFigureAndSelection(testCase)
            [model,X]=fixture();
            viewer=patworks.plotting.LatentDiagnosticsPlot(model,X);
            testCase.addTeardown(@() delete(viewer));
            [first,~]=viewer.show(Visible="off");
            viewer.selectSamples("calibration",7);
            [second,ax]=viewer.show(Visible="off");
            testCase.verifyFalse(isgraphics(first));
            testCase.verifyTrue(isgraphics(second));
            testCase.verifyEqual(viewer.exportSelected().OriginalRow,7);
            testCase.verifyNumElements(findobj(second,'Tag','LatentDiagnosticsComponentSelector'),1);
            testCase.verifyNumElements(findall(ax(1),'Tag','LatentDiagnosticsSelected'),1);
        end

        function uncenteredPcrLabelsZeroOriginDistance(testCase)
            [~,X]=fixture(); y=X*[1;-.4;.2;.7;-.3;.1;.4];
            model=patworks.regression.PCR(NumComponents=2,FitIntercept=false,NJobs=1).fit(X+2,y);
            viewer=patworks.plotting.LatentDiagnosticsPlot(model,X+2);
            testCase.addTeardown(@() delete(viewer));
            [~,ax]=viewer.show(Visible="off");
            testCase.verifyEqual(string(ax(1).XLabel.String),"Zero-origin score distance");
            testCase.verifyFalse(contains(string(ax(3).YLabel.String),'Hotelling'));
        end

        function selectionAndComponentEventsExposeCurrentState(testCase)
            [model,X]=fixture();
            viewer=patworks.plotting.LatentDiagnosticsPlot(model,X);
            testCase.addTeardown(@() delete(viewer));
            fig=figure('Visible','off'); testCase.addTeardown(@() closeValid(fig));
            selected=addlistener(viewer,'SelectionChanged', ...
                @(source,~) setappdata(fig,'SelectedRows',source.exportSelected().OriginalRow));
            changed=addlistener(viewer,'ComponentChanged', ...
                @(source,~) setappdata(fig,'Component',source.Component));
            testCase.addTeardown(@() delete(selected)); testCase.addTeardown(@() delete(changed));
            viewer.selectSamples("calibration",[8 3]); viewer.setComponent(1);
            testCase.verifyEqual(getappdata(fig,'SelectedRows'),[8;3]);
            testCase.verifyEqual(getappdata(fig,'Component'),1);
        end
    end
end

function [model,X,T]=fixture()
    rows=(1:24).';
    X=sin(rows*(1:7)/11)+cos(rows*(1:7)/17)+.04*sin(rows.^2*(1:7)/13);
    model=patworks.decomposition.PCA(NumComponents=3).fit(X);
    T=X([3 8 13 18],:)+.03*cos((1:4).'*(1:7));
end

function closeValid(fig)
    if isgraphics(fig,'figure'), close(fig); end
end

function removeFile(file)
    if isfile(file), delete(file); end
end
