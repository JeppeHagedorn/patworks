classdef InnerRelationsInspectorTest < matlab.unittest.TestCase
    %InnerRelationsInspectorTest - Integrate fitted component diagnostics
    methods (TestClassSetup)
        function addProject(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test)
        function dataGetterUsesFittedPipeline(testCase)
            [model,X,y,Xtest,ytest] = regressionData();
            inspector = patworks.inspector.PLSInspector( ...
                model,X,y,XTest=Xtest,YTest=ytest);
            actual = inspector.getInnerRelations('test',Components=[3 1]);
            expected = patworks.inspector.plsInnerRelations(model,Xtest,ytest,Components=[3 1]);
            testCase.verifyEqual(actual,expected);
        end
        function projectionModePreservesExistingScoreGetter(testCase)
            [model,X,y] = regressionData();
            inspector = patworks.inspector.PLSInspector(model,X,y);
            before = inspector.getYScores();
            projection = inspector.getInnerRelations(YScoreMode='projection');
            % Y is fitted exactly by two components here: the third is
            % rounding error (||X'Y|| about 6e-16 of its start), unstable
            % since 0.21, and has no projection score.
            valid = projection.ValidComponents;
            testCase.verifyEqual(valid,[true true false]);
            testCase.verifyEqual(projection.YScores(:,valid),before(:,valid),AbsTol=1e-12);
            testCase.verifyTrue(all(isnan(projection.YScores(:,~valid)),'all'));
            testCase.verifyEqual(inspector.getYScores(),before);
        end
        function missingSplitHasExplicitDiagnostic(testCase)
            [model,X,y] = regressionData();
            inspector = patworks.inspector.PLSInspector(model,X,y);
            testCase.verifyError(@() inspector.getInnerRelations('test'), ...
                'patworks:inspector:DatasetUnavailable');
        end
    end
    methods (Test,TestTags={'Graphics'})
        function createsOverviewWithHeldoutObservedResponses(testCase)
            [model,X,y,Xtest,ytest] = regressionData();
            inspector = patworks.inspector.PLSInspector( ...
                model,X,y,XTest=Xtest,YTest=ytest);
            testCase.addTeardown(@() inspector.closeFigures());
            [fig,ax,display] = inspector.createInnerRelationsPlot(Visible='off');
            testCase.verifyTrue(isgraphics(fig,'figure'));
            testCase.verifyNumElements(ax,3);
            testCase.verifySize(display.getData().Test.XScores,[size(Xtest,1),3]);
            expected = inspector.getInnerRelations('test');
            testCase.verifyEqual(display.getData().Test.YScores,expected.YScores);
        end
        function requestedComponentsAndOwnedFigureLifecycleArePreserved(testCase)
            [model,X,y] = regressionData();
            inspector = patworks.inspector.PLSInspector(model,X,y);
            unrelated = figure('Visible','off');
            testCase.addTeardown(@() close(unrelated));
            [fig,ax,display] = inspector.createInnerRelationsPlot( ...
                Components=[3 1],Visible='off');
            testCase.verifyEqual(display.getData().Components,[3 1]);
            testCase.verifyNumElements(ax,2);
            inspector.closeFigures();
            testCase.verifyFalse(isgraphics(fig));
            testCase.verifyTrue(isgraphics(unrelated));
        end
        function categoricalPaletteMatchesAcrossSplitMemberships(testCase)
            T = (-2:2).'; U = 2*T;
            display = patworks.plotting.InnerRelationsPlot(T,U, ...
                ColorBy=["A";"B";"A";"B";"A"], ...
                XTestScores=[0;1],YTestScores=[0;2],TestColorBy=["B";"B"]);
            [fig,ax] = display.show(Visible='off');
            testCase.addTeardown(@() close(fig));
            train = findobj(ax,'Type','scatter','DisplayName','Calibration - B');
            heldout = findobj(ax,'Type','scatter','DisplayName','Test - B');
            testCase.verifyEqual(train.CData(1,:),heldout.CData(1,:));
        end
        function continuousColorLimitsUseOneExplicitVisualScale(testCase)
            display = patworks.plotting.InnerRelationsPlot((1:4).',(1:4).', ...
                ColorBy=(1:4).',ColorMode='continuous', ...
                XTestScores=5,YTestScores=5,TestColorBy=8);
            [fig,ax] = display.show(Visible='off');
            testCase.addTeardown(@() close(fig));
            testCase.verifyEqual(ax.CLim,[1 8]);
        end
    end
end

function [model,X,y,Xtest,ytest] = regressionData()
    rows = (1:36).'; columns = 1:8;
    X = cos(pi*(rows-.5)*columns/36)+columns;
    y = [2*X(:,1)+.4*X(:,3),X(:,2)-.2*X(:,5)];
    Xtest = cos(pi*((.75:4:35).'- .5)*columns/36)+columns;
    ytest = [2*Xtest(:,1)+.4*Xtest(:,3),Xtest(:,2)-.2*Xtest(:,5)];
    model = patworks.Pipeline({patworks.preprocessing.StandardScaler(), ...
        patworks.regression.PLS(NumComponents=3,Scale=false)});
    model = model.fit(X,y);
end
