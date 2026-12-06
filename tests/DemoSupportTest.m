classdef DemoSupportTest < matlab.unittest.TestCase
    %DemoSupportTest - Verify reproducible demo data and isolated execution

    properties (TestParameter)
        sizeCase = struct( ...
            'small',struct('Variables',250,'Samples',32,'CalRows',24,'TestRows',8), ...
            'wide',struct('Variables',3000,'Samples',40,'CalRows',30,'TestRows',10))
    end

    methods (TestClassSetup)
        function addDemoFolders(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(root,'examples')));
        end
    end

    methods (Test)
        function localDataStreamPreservesGlobalStateAndRepeats(testCase)
            original = rng;
            testCase.addTeardown(@() rng(original));

            first = demoSupport.makeSpectra();
            afterFirst = rng;
            repeated = demoSupport.makeSpectra();

            testCase.verifyEqual(afterFirst,original);
            testCase.verifyEqual(rng,original);
            testCase.verifyEqual(repeated.Cal.Noisy,first.Cal.Noisy);
            testCase.verifyEqual(repeated.Test.Observed,first.Test.Observed);
        end

        function defaultPartitionKeepsReplicateGroupsTogether(testCase)
            d = demoSupport.makeSpectra();
            [~,~,groupIndex] = unique(d.Cal.Groups);
            counts = accumarray(groupIndex,1);
            minimumFold = accumarray(groupIndex,d.Cal.FoldIDs,[],@min);
            maximumFold = accumarray(groupIndex,d.Cal.FoldIDs,[],@max);

            testCase.verifySize(d.Cal.Clean,[24 512]);
            testCase.verifySize(d.Test.Clean,[8 512]);
            testCase.verifySize(d.Axis,[1 512]);
            testCase.verifyEmpty(intersect(d.Cal.Groups,d.Test.Groups));
            testCase.verifyEqual(counts,2*ones(12,1));
            testCase.verifyEqual(minimumFold,maximumFold);
            testCase.verifyEqual(unique(d.Cal.FoldIDs),[1;2;3]);
        end

        function requestedSizesPropagateToSpectraAndTruth(testCase,sizeCase)
            d = demoSupport.makeSpectra(NumVariables=sizeCase.Variables, ...
                NumSamples=sizeCase.Samples);

            testCase.verifySize(d.Cal.Observed,[sizeCase.CalRows sizeCase.Variables]);
            testCase.verifySize(d.Test.Observed,[sizeCase.TestRows sizeCase.Variables]);
            testCase.verifySize(d.Test.FirstDerivative, ...
                [sizeCase.TestRows sizeCase.Variables]);
            testCase.verifySize(d.Cal.y,[sizeCase.CalRows 1]);
            testCase.verifySize(d.Axis,[1 sizeCase.Variables]);
            testCase.verifyEmpty(intersect(d.Cal.Groups,d.Test.Groups));
        end

        function calibrationStatisticsUseTheThreePredictionSets(testCase)
            yCal = [1;2;3];
            [statistics,fig] = demoSupport.calibrationPerformance( ...
                yCal,yCal,yCal+1,[2;4],[1;7],CreateFigure=false);
            summary = statistics.Summary;
            testCase.verifyEmpty(fig);
            testCase.verifyEqual(summary.RMSELabel,["RMSEC";"RMSECV";"RMSEP"]);
            testCase.verifyEqual(summary.RMSE,[0;1;sqrt(5)],AbsTol=1e-12);
            testCase.verifyEqual(summary.Bias,[0;1;1],AbsTol=1e-12);
            testCase.verifyEqual(summary.R2,[1;-.5;-4],AbsTol=1e-12);
            testCase.verifyEqual(summary.SEP,[0;0;sqrt(8)],AbsTol=1e-12);
            testCase.verifyEqual(statistics.Residuals,[0;0;0;1;1;1;-1;3]);
        end

        function demoDefaultsMatchSessionAndAllowQuietRun(testCase)
            previous = getenv("PATWORKS_DEMO_STEPS");
            testCase.addTeardown(@setenv,"PATWORKS_DEMO_STEPS",previous);
            setenv("PATWORKS_DEMO_STEPS","");
            modes = {true,"echo"};
            testCase.verifyEqual(demoSupport.defaultStepMode(),modes{1+batchStartupOptionUsed});
            setenv("PATWORKS_DEMO_STEPS","echo");
            testCase.verifyEqual(demoSupport.defaultStepMode(),"echo");
            setenv("PATWORKS_DEMO_STEPS"," OFF ");
            testCase.verifyFalse(demoSupport.defaultStepMode());
            setenv("PATWORKS_DEMO_STEPS","");
            quiet = evalc('demoPLSValidation(CreateFigures=false,PauseBetweenSteps=false);');
            testCase.verifyFalse(contains(quiet,newline+"1. "));
        end

        function analyticalDerivativeAgreesWithPhysicalFiniteDifferences(testCase)
            d = demoSupport.makeSpectra(NumVariables=2048);
            finiteDifference = (d.Cal.Clean(:,3:end)- ...
                d.Cal.Clean(:,1:end-2))/(2*d.DeltaX);
            analytical = d.Cal.FirstDerivative(:,2:end-1);

            % Central differences have a finite grid error near narrow peaks.
            testCase.verifyEqual(finiteDifference,analytical,AbsTol=5e-6);
            testCase.verifyEqual(diff(d.Axis), ...
                repmat(d.DeltaX,1,numel(d.Axis)-1),AbsTol=3e-13);
        end
    end

    methods (Test,TestTags={'Graphics','Demos'})
        function figuresAreHiddenOnlyInBatchSessions(testCase)
            % MATLAB Online has no local desktop, so the default must not
            % ask for one: only a -batch start hides the demo figures.
            expected = 'on';
            if batchStartupOptionUsed
                expected = 'off';
            end
            testCase.verifyEqual(demoSupport.defaultVisibility(),expected);
        end

        function snvClickPairsTheSameScansAcrossBothPanels(testCase)
            r = demoSNV(Visible="off",PauseBetweenSteps=false);
            testCase.addTeardown(@() closeIfValid(r.Figures));
            d = demoSupport.makeSpectra();
            raw = d.Test.Scatter;
            normalized = (raw-mean(raw,2))./std(raw,1,2);
            rawAx = findobj(r.Figures,'Tag','SNVRaw');
            snvAx = findobj(r.Figures,'Tag','SNVCorrected');
            testCase.assertNumElements(rawAx,1);
            testCase.assertNumElements(snvAx,1);
            other = find(d.Test.Groups~=r.HighlightedSpecimen,1);
            line = findobj(rawAx,'Type','line','UserData',other);
            feval(line.ButtonDownFcn,line,[]);
            focus = d.Test.Groups(other);
            for row = 1:size(raw,1)
                before = findobj(rawAx,'Type','line','UserData',row);
                after = findobj(snvAx,'Type','line','UserData',row);
                testCase.verifyEqual(before.YData,raw(row,:));
                testCase.verifyEqual(after.YData,normalized(row,:),AbsTol=1e-12);
                testCase.verifyEqual(before.Color,after.Color);
                testCase.verifyEqual(before.LineWidth==2,d.Test.Groups(row)==focus);
                testCase.verifyEqual(after.LineWidth,before.LineWidth);
            end
            [~,largest] = max(r.PairComparison.RawPairRMS);
            testCase.verifyEqual(r.HighlightedSpecimen,r.PairComparison.Specimen(largest));
            testCase.verifyLessThan(r.Metrics.MaxFormulaError,1e-12);
        end

        function galleryCapturesRawHighlightedAndCorrectedStates(testCase)
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            report = runDemos(Names="demoSNV",Visible="off",OutputFolder=folder.Folder, ...
                PauseBetweenSteps=false);
            steps = report.Results.Steps;
            testCase.verifyEqual([steps.Number],1:3);
            testCase.verifySubstring(steps(1).Code,"rawLines = plot(axRaw,wavelength,raw.');");
            testCase.verifyFalse(contains(steps(1).Code,"fitted.transform"));
            testCase.verifySubstring(steps(2).Code,"max(rawGap)");
            testCase.verifySubstring(steps(3).Code,"fitted.transform(raw)");
            for k = 1:3
                testCase.assertNumElements(steps(k).FigureFiles,1);
                testCase.verifyTrue(isfile(steps(k).FigureFiles(1)));
            end
            testCase.verifyFalse(isequal(imread(steps(1).FigureFiles(1)),imread(steps(2).FigureFiles(1))));
            testCase.verifyFalse(isequal(imread(steps(2).FigureFiles(1)),imread(steps(3).FigureFiles(1))));
            testCase.verifySubstring(steps(2).Observations(1),"SimulatedGain");
            testCase.verifySubstring(steps(3).Observations(1),"SNVPopulationSD");
            page = fileread(fullfile(folder.Folder,'index.html'));
            testCase.verifySubstring(page,"demoSNV_step01_01.png");
            testCase.verifySubstring(page,"demoSNV_step02_01.png");
            testCase.verifySubstring(page,"demoSNV_01.png");
        end

        function figureExportFailureIsCountedInTheGallery(testCase)
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            % A directory at the expected PNG path prevents the image write.
            mkdir(fullfile(folder.Folder,'demoSNV_01.png'));
            testCase.verifyError(@()runDemos(Names="demoSNV",OutputFolder=folder.Folder,PauseBetweenSteps=false), ...
                'patworks:demos:ExecutionFailed');
            report = jsondecode(fileread(fullfile(folder.Folder,'demo_report.json')));
            testCase.verifyEqual(report.Failed,1);
            testCase.verifyEqual(report.Passed,0);
            testCase.verifyEqual(report.Results.Status,'failed');
            testCase.verifyNotEmpty(report.Results.ErrorReport);
        end

        function runnerKeepsPreExistingFiguresAndClosesItsOwn(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            before = findall(groot,'Type','figure');
            kept = figure('Visible','off','Name','Pre-existing demo-test figure');
            testCase.addTeardown(@() closeIfValid(kept));
            ax = axes(kept);
            line = plot(ax,[0 1],[1 2]);
            originalPath = path;
            outputFolder = tempname(fullfile(root,'artifacts'));
            report = runDemos(Names="demoSNV",Visible='off', ...
                ExportFigures=false,CloseFigures=true, ...
                OutputFolder=outputFolder,PauseBetweenSteps=false);

            testCase.verifyEqual(report.Passed,1);
            testCase.verifyEqual(report.Failed,0);
            testCase.verifyEqual(report.Skipped,0);
            testCase.verifyEmpty(report.Results.FigureFiles);
            testCase.verifyTrue(isgraphics(kept,'figure'));
            testCase.verifyTrue(isgraphics(line,'line'));
            testCase.verifyEqual(numel(findall(groot,'Type','figure')),numel(before)+1);
            testCase.verifyEqual(path,originalPath);
        end
    end
end

function closeIfValid(fig)
    if isgraphics(fig,'figure')
        close(fig);
    end
end
