classdef PaletteConsistencyTest < matlab.unittest.TestCase
    methods (TestClassSetup)
        function addProject(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root,'examples')));
        end
    end
    methods (TestMethodSetup)
        function useFactoryColors(testCase)
            originalOrder=get(groot,'DefaultAxesColorOrder');
            originalMap=get(groot,'DefaultFigureColormap');
            testCase.addTeardown(@() set(groot,'DefaultAxesColorOrder',originalOrder, ...
                'DefaultFigureColormap',originalMap));
            set(groot,'DefaultAxesColorOrder',get(groot,'FactoryAxesColorOrder'), ...
                'DefaultFigureColormap',parula(256));
        end
    end
    methods (Test,TestTags={'Graphics'})
        function continuousDefaultUsesViridisWithoutStartup(testCase)
            values=(0:5).';
            plotObject=patworks.plotting.ScoresPlot([values values.^2], ...
                ColorBy=values,ColorMode='continuous');
            [fig,ax]=plotObject.show(Visible='off');
            testCase.addTeardown(@() close(fig));
            expected=patworks.plotting.internal.colorMap('viridis');
            points=findobj(ax,'Type','scatter');
            testCase.verifyEqual(colormap(ax),expected,AbsTol=1e-15);
            testCase.verifyEqual(points.CData([1 end],:),expected([1 end],:),AbsTol=1e-15);
        end
        function categoricalDefaultsAgreeWithLineOrder(testCase)
            actual=patworks.plotting.getColorsFromLabels(["C";"A";"B";"C"]);
            expected=patworks.plotting.internal.colorMap('tab10');
            testCase.verifyEqual(actual(:,1:3),expected([3 1 2 3],:),AbsTol=1e-15);
        end
        function categoriesCycleThroughTab10(testCase)
            labels=compose('class%02d',(1:12).');
            actual=patworks.plotting.getColorsFromLabels(labels);
            expected=patworks.plotting.internal.colorMap('tab10');
            testCase.verifyEqual(actual(:,1:3),expected([1:10 1 2],:),AbsTol=1e-15);
        end
        function packageFigureOwnsDefaultsWithoutChangingRoot(testCase)
            original=get(groot,'DefaultAxesColorOrder');
            testCase.addTeardown(@() set(groot,'DefaultAxesColorOrder',original));
            factory=get(groot,'FactoryAxesColorOrder');
            set(groot,'DefaultAxesColorOrder',factory);
            [fig,ax]=patworks.plotting.setupFigure(Visible='off');
            testCase.addTeardown(@() close(fig));
            testCase.verifyEqual(ax.ColorOrder,patworks.plotting.internal.colorMap('tab10'));
            testCase.verifyEqual(colormap(ax),patworks.plotting.internal.colorMap('viridis'));
            testCase.verifyEqual(get(groot,'DefaultAxesColorOrder'),factory);
        end
        function demoFigureStylesAxesCreatedLater(testCase)
            fig=demoSupport.newFigure('Palette regression',Visible='off');
            testCase.addTeardown(@() close(fig));
            ax=axes(fig);
            testCase.verifyEqual(ax.ColorOrder,patworks.plotting.internal.colorMap('tab10'));
            testCase.verifyEqual(colormap(ax),patworks.plotting.internal.colorMap('viridis'));
        end
        function learnFigureUsesPixelUnitsRegardlessOfRoot(testCase)
            original=get(groot,'DefaultFigureUnits');
            originalPosition=get(groot,'DefaultFigurePosition');
            testCase.addTeardown(@() set(groot,'DefaultFigureUnits',original, ...
                'DefaultFigurePosition',originalPosition));
            set(groot,'DefaultFigureUnits','centimeters','DefaultFigurePosition',[1 1 12 8]);
            fig=patworks.internal.learn.newFigure('Pixel-unit regression',[50 50 400 300]);
            testCase.addTeardown(@() close(fig));
            testCase.verifyEqual(string(fig.Units),"pixels");
            testCase.verifyEqual(fig.Position(3:4),[400 300],AbsTol=1e-9);
        end
        function existingFactoryAxesReceivePackageDefaults(testCase)
            fig=figure('Visible','off');
            testCase.addTeardown(@() close(fig));
            ax=axes(fig,'ColorOrder',get(groot,'FactoryAxesColorOrder'));
            plotObject=patworks.plotting.SpectraPlot(1:3,[1 2 1;2 1 2]);
            plotObject.render(ax);
            testCase.verifyEqual(ax.ColorOrder,patworks.plotting.internal.colorMap('tab10'));
        end
        function explicitCustomColorsAndColormapRemainSupported(testCase)
            custom=flipud(patworks.plotting.internal.colorMap('viridis'));
            plotObject=patworks.plotting.ScoresPlot([(0:5).' (0:5).'], ...
                ColorBy=(0:5).',ColorMode='continuous',Colormap=custom);
            [fig,ax]=plotObject.show(Visible='off');
            testCase.addTeardown(@() close(fig));
            testCase.verifyEqual(colormap(ax),custom);
        end
        function explicitExistingAxesColorsRemainSupported(testCase)
            custom=[0.1 0.2 0.3;0.9 0.8 0.7];
            fig=figure('Visible','off');
            testCase.addTeardown(@() close(fig));
            ax=axes(fig,'ColorOrder',custom);
            plotObject=patworks.plotting.SpectraPlot(1:3,[1 2 1;2 1 2]);
            plotObject.render(ax);
            testCase.verifyEqual(ax.ColorOrder,custom);
        end
        function datasetRolesUseFirstThreeTab10Colors(testCase)
            actual=patworks.plotting.Style.DatasetColors;
            testCase.verifyEqual(actual,struct('train','#4E79A7','test','#F28E2B','val','#59A14F'));
        end
        function regressionResidualsCycleTab10BeyondTenBatches(testCase)
            y = linspace(1,12,24).';
            yhat = y + 0.05*sin(y);
            batches = compose("Batch-%02d",repelem((1:12).',2));
            stats = patworks.metrics.regressionStatistics(y,yhat,Batches=batches);
            [fig,view] = patworks.plotting.plotRegressionResiduals(stats,Visible="off");
            testCase.addTeardown(@() close(fig));
            tab10 = patworks.plotting.internal.colorMap('tab10');
            expected = tab10(mod((1:12)-1,10)+1,:);
            testCase.verifyEqual(colormap(view.Axes(1)),expected,AbsTol=1e-15);
        end
    end
end
