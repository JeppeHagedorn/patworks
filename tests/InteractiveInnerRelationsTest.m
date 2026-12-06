classdef InteractiveInnerRelationsTest < matlab.unittest.TestCase
    methods (TestClassSetup)
        function project(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root,'tests')));
        end
    end
    methods (Test)
        function identityMapKeepsReorderedSourceRows(testCase)
            display=fixture();map=display.getSampleMap();
            testCase.verifyEqual(map.OriginalRow,[18;7;31;4;22;902;801]);
            testCase.verifyEqual(map.SampleID,["dup";"b";"dup";"d";"e";"dup";"outside"]);
            testCase.verifyEqual(map.InputRow,[1;2;3;4;5;1;2]);
            testCase.verifyTrue(isa(display,'patworks.plotting.Display'));
        end
        function selectedScoresRetainEveryComponentAndCalibrationFit(testCase)
            display=fixture();before=display.getData();
            selected=display.selectSamples("calibration",[31 18]);
            after=display.getData();
            testCase.verifyEqual(selected.OriginalRow,[31;31;18;18]);
            testCase.verifyEqual(selected.Component,[1;2;1;2]);
            testCase.verifyEqual(selected.XScore,[0;1;-2;-3]);
            testCase.verifyEqual(after.Calibration.Statistics,before.Calibration.Statistics);
        end
        function repeatedIDsRequireExplicitRows(testCase)
            display=fixture();
            testCase.verifyError(@()display.selectSamples("dup"), ...
                'patworks:plotting:AmbiguousDiagnosticSample');
            testCase.verifyError(@()display.selectSamples("test",999), ...
                'patworks:plotting:UnknownDiagnosticSample');
        end
        function mixedKeysAreTransferredAtomically(testCase)
            display=fixture();keys=struct('Cohort',{"test","calibration"},'OriginalRow',{801,7});
            selected=display.selectSamples(keys);
            testCase.verifyEqual(selected.Cohort,["test";"test";"calibration";"calibration"]);
            testCase.verifyEqual([display.Selection.OriginalRow],[801 7]);
            testCase.verifyEmpty(display.selectSamples([]));
        end
        function invalidMixedKeysKeepThePreviousSelection(testCase)
            display=fixture();display.selectSamples("calibration",7);
            keys=struct('Cohort',{"calibration","test"}, ...
                'OriginalRow',{18,[902 801]});
            testCase.verifyError(@()display.selectSamples(keys), ...
                'patworks:plotting:UnknownDiagnosticSample');
            testCase.verifyEqual(display.Selection.OriginalRow,7);
            testCase.verifyError(@()display.selectSamples("calibration",flintmax+2), ...
                'patworks:plotting:UnknownDiagnosticSample');
            testCase.verifyEqual(display.Selection.OriginalRow,7);
        end
        function sourceRowsRejectUnrepresentableIntegerIdentities(testCase)
            testCase.verifyError(@()patworks.plotting.InnerRelationsPlot([1 2],[3 4], ...
                OriginalRows=flintmax+2),'patworks:plotting:InvalidDiagnosticRows');
        end
        function pointCallbacksToggleOriginalRowsAcrossPanels(testCase)
            display=fixture();[fig,axesHandles]=display.show(Visible="off");
            testCase.addTeardown(@()close(fig));
            points=findobj(axesHandles(1),'Tag','InnerRelationsCalibration');
            callback=points.ButtonDownFcn;
            callback(points,struct('DataIndex',3,'SelectionType','normal'));
            testCase.verifyEqual(display.Selection.OriginalRow,31);
            testCase.verifyNumElements(findall(fig,'Tag','InnerRelationsSelected'),2);
            callback(points,struct('DataIndex',2,'SelectionType','extend'));
            testCase.verifyEqual([display.Selection.OriginalRow],[31 7]);
            callback(points,struct('DataIndex',3,'SelectionType','extend'));
            testCase.verifyEqual(display.Selection.OriginalRow,7);
        end
        function linksSynchronizeBothDirectionsAndFilterMissingCohorts(testCase)
            first=fixture();t=(-2:2)';
            second=patworks.plotting.InnerRelationsPlot([t,2*t+1],[t,-t], ...
                OriginalRows=[18 7 31 4 22]);
            link=patworks.plotting.linkSelections({first,second});
            testCase.addTeardown(@()delete(link));
            first.selectSamples("calibration",[31 7]);
            testCase.verifyEqual([second.Selection.OriginalRow],[31 7]);
            second.selectSamples("calibration",22);
            testCase.verifyEqual(first.Selection.OriginalRow,22);
            first.selectSamples("test",801);
            testCase.verifyEmpty(second.Selection);
        end
        function deletingLinkDoesNotCloseOrChangeViews(testCase)
            first=fixture();second=fixture();
            link=patworks.plotting.linkSelections({first,second});
            first.selectSamples("calibration",7);delete(link);
            first.selectSamples("calibration",31);
            testCase.verifyEqual(second.Selection.OriginalRow,7);
        end
        function closeOnlyOwnFiguresAndRetainCallerAxes(testCase)
            display=fixture();caller=figure('Visible','off');
            testCase.addTeardown(@()close(caller));
            axesHandles=[axes(caller,Position=[.1 .2 .35 .6]),axes(caller,Position=[.55 .2 .35 .6])];
            callerLine=plot(axesHandles(1),[0 1],[4 5]);xlabel(axesHandles(1),'Caller label');
            display.render(axesHandles);[owned,~]=display.show(Visible="off");
            display.closeFigures();
            testCase.verifyTrue(isgraphics(caller));testCase.verifyTrue(isgraphics(callerLine));
            testCase.verifyFalse(isgraphics(owned));
            testCase.verifyEqual(string(axesHandles(1).XLabel.String),"Caller label");
            testCase.verifyFalse(ishold(axesHandles(1)));
        end
        function inspectorExposesBothNewDiagnosticViews(testCase)
            [model,X,Y]=modelFixture();
            inspector=patworks.inspector.PLSInspector(model,X,Y,XTest=X(1:3,:),YTest=Y(1:3,:));
            numerical=inspector.getLatentDiagnostics(Components=[2 1]);
            testCase.verifyEqual(numerical.Components,[2 1]);
            [latentFigure,~,latent]=inspector.createLatentDiagnosticsPlot(Visible="off");
            [cookFigure,~,cook]=inspector.createCooksDistancePlot(Visible="off",Response=2);
            testCase.addTeardown(@()inspector.closeFigures());
            testCase.verifyEqual(cook.Response,2);testCase.verifyEqual(latent.Component,2);
            testCase.verifyTrue(isgraphics(latentFigure));testCase.verifyTrue(isgraphics(cookFigure));
            testCase.verifyEqual(inspector.getRegressionInfluence().CooksDistance, ...
                patworks.inspector.regressionInfluence(model,X,Y).CooksDistance,AbsTol=1e-12);
        end
        function diagnosticAndRelationViewsShareSelectionsAndComponents(testCase)
            [model,X,Y]=modelFixture();
            q=patworks.plotting.LatentDiagnosticsPlot(model,X,XTest=X(1:3,:));
            cook=patworks.plotting.RegressionInfluencePlot(model,X,Y);
            inner=patworks.plotting.InnerRelationsPlot(model.XScores,model.XScores, ...
                XTestScores=model.transform(X(1:3,:)),YTestScores=model.transform(X(1:3,:)));
            link=patworks.plotting.linkSelections({q,cook,inner},LinkComponents=true);
            testCase.addTeardown(@()delete(link));
            q.setComponent(1);q.selectSamples("calibration",[7 3]);
            testCase.verifyEqual(cook.Component,1);
            testCase.verifyEqual([inner.Selection.OriginalRow],[7 3]);
            cook.selectSamples("calibration",9);testCase.verifyEqual(q.Selection.OriginalRow,9);
            q.selectSamples("test",2);testCase.verifyEmpty(cook.Selection);
            testCase.verifyEqual(inner.Selection.Cohort,"test");
        end
        function inspectorCohortTogglesIgnoreExcludedMappings(testCase)
            [model,X,Y]=modelFixture();
            metadata=struct('OriginalRows',(201:224)', ...
                'SampleIDs',"metadata-"+string((1:24)'));
            inspector=patworks.inspector.PLSInspector(model,X,Y, ...
                XTest=X(1:3,:),YTest=Y(1:3,:),XValidation=X(4:5,:),YValidation=Y(4:5,:), ...
                Metadata=metadata);
            testCase.addTeardown(@()inspector.closeFigures());
            sourceRows=(101:124)';ids="source-"+sourceRows;
            [~,~,latent]=inspector.createLatentDiagnosticsPlot(Visible="off", ...
                IncludeTest=false,IncludeValidation=false,OriginalRows=sourceRows, ...
                SampleIDs=ids,TestSampleIDs=["t1" "t2" "t3"], ...
                ValidationSampleIDs=["v1" "v2"],TestOriginalRows=[70 30 90], ...
                ValidationOriginalRows=[500 200]);
            [~,~,inner]=inspector.createInnerRelationsPlot(Visible="off", ...
                IncludeTest=false,IncludeValidation=false,OriginalRows=sourceRows, ...
                TestOriginalRows=[70 30 90],ValidationOriginalRows=[500 200]);
            latentMap=latent.getSampleMap();innerMap=inner.getSampleMap();
            testCase.verifyEqual(latentMap.OriginalRow,sourceRows);
            testCase.verifyEqual(latentMap.SampleID,ids);
            testCase.verifyEqual(innerMap.OriginalRow,sourceRows);
            testCase.verifyEqual(unique(latentMap.Cohort),"calibration");
            testCase.verifyEqual(unique(innerMap.Cohort),"calibration");
        end
        function inspectorAbsentCohortsIgnoreMappings(testCase)
            [model,X,Y]=modelFixture();
            metadata=struct('OriginalRows',(1:24)', ...
                'SampleIDs',"metadata-"+string((1:24)'));
            inspector=patworks.inspector.PLSInspector(model,X,Y,Metadata=metadata);
            testCase.addTeardown(@()inspector.closeFigures());
            [~,~,latent]=inspector.createLatentDiagnosticsPlot(Visible="off", ...
                TestSampleIDs=["t1" "t2"],ValidationSampleIDs="v1", ...
                TestOriginalRows=[99 12],ValidationOriginalRows=80);
            [~,~,inner]=inspector.createInnerRelationsPlot(Visible="off", ...
                TestOriginalRows=[99 12],ValidationOriginalRows=80);
            latentMap=latent.getSampleMap();innerMap=inner.getSampleMap();
            testCase.verifyEqual(latentMap.OriginalRow,(1:size(X,1))');
            testCase.verifyEqual(innerMap.OriginalRow,(1:size(X,1))');
            testCase.verifyEqual(unique(latentMap.Cohort),"calibration");
            testCase.verifyEqual(unique(innerMap.Cohort),"calibration");
        end
        function inspectorQueryMapsDoNotInheritCalibrationMetadata(testCase)
            [model,X,Y]=modelFixture();sourceRows=(101:124)';
            metadata=struct('OriginalRows',sourceRows, ...
                'SampleIDs',"calibration-"+sourceRows,'XAxis',1200:1203);
            inspector=patworks.inspector.PLSInspector(model,X,Y, ...
                XTest=X(1:3,:),YTest=Y(1:3,:),XValidation=X(4:5,:),YValidation=Y(4:5,:), ...
                Metadata=metadata);
            testCase.addTeardown(@()inspector.closeFigures());
            [~,~,viewer]=inspector.createLatentDiagnosticsPlot(Visible="off");
            map=viewer.getSampleMap();data=viewer.getData();
            testCase.verifyEqual(map.OriginalRow,[sourceRows;1;2;3;1;2]);
            testCase.verifyEqual(map.SampleID(25:27),["test-1";"test-2";"test-3"]);
            testCase.verifyEqual(map.SampleID(28:29),["validation-1";"validation-2"]);
            testCase.verifyEqual(data.Metadata.XAxis,metadata.XAxis);
            testCase.verifyEqual(data.TestMetadata.XAxis,metadata.XAxis);
            testCase.verifyEqual(data.TestMetadata.OriginalRows,(1:3)');
            testCase.verifyEqual(data.ValidationMetadata.SampleIDs,["validation-1";"validation-2"]);
        end
        function inspectorPreprocessingConsumesResolvedQueryIdentities(testCase)
            [~,X,Y]=modelFixture();sourceRows=(101:124)';
            metadata=struct('OriginalRows',sourceRows, ...
                'SampleIDs',"calibration-"+sourceRows,'XAxis',1200:1203);
            prefix=latentdiagnosticstest.RowIdentityPrefix(size(X,2));
            calibration=prefix.transform(X,Metadata=metadata);
            final=patworks.regression.PLS(NumComponents=2).fit(calibration,Y);
            model=patworks.Pipeline.fromFittedSteps({prefix,final});
            inspector=patworks.inspector.PLSInspector(model,X,Y, ...
                XTest=X(1:3,:),YTest=Y(1:3,:),Metadata=metadata);
            testCase.addTeardown(@()inspector.closeFigures());
            [~,~,viewer]=inspector.createLatentDiagnosticsPlot(Visible="off", ...
                TestOriginalRows=[70 30 90],TestSampleIDs=["first" "second" "third"]);
            data=viewer.getData();
            query=X(1:3,:)+1e-3*[70;30;90]+1e-4*[5;6;5];
            expected=patworks.inspector.latentDiagnostics(final,calibration,XTest=query);
            testCase.verifyEqual(data.Test.Q,expected.Test.Q,AbsTol=1e-12);
            testCase.verifyEqual(data.Test.T2,expected.Test.T2,AbsTol=1e-12);
            numerical=inspector.getLatentDiagnostics();
            localQuery=X(1:3,:)+1e-3*(1:3)'+1e-4*6;
            localExpected=patworks.inspector.latentDiagnostics(final,calibration,XTest=localQuery);
            testCase.verifyEqual(numerical.Test.Q,localExpected.Test.Q,AbsTol=1e-12);
            testCase.verifyEmpty(fieldnames(numerical.ValidationMetadata));
        end
    end
end
function display=fixture()
    t=(-2:2)';T=[t,2*t+1];U=[1.5*t+.25,-t+2];
    display=patworks.plotting.InnerRelationsPlot(T,U, ...
        SampleIDs=["dup","b","dup","d","e"],OriginalRows=[18 7 31 4 22], ...
        XTestScores=[3 7;4 9],YTestScores=[4 0;5 -1], ...
        TestSampleIDs=["dup","outside"],TestOriginalRows=[902 801]);
end
function [model,X,Y]=modelFixture()
    t=(1:24)';X=[sin(t/3),cos(t/5),t/24,sin(t/7)];
    Y=[2*X(:,1)-X(:,2)+.04*cos(t),X(:,3)+.2*X(:,4)+.02*sin(2*t)];
    model=patworks.regression.PLS(NumComponents=2).fit(X,Y);
end
