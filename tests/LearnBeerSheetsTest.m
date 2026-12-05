classdef LearnBeerSheetsTest < matlab.unittest.TestCase
    %LearnBeerSheetsTest - Verify the beer lessons and their calibration references

    properties (TestParameter)
        sheetName = {"beerPredictionIntervals","beerBootstrapUncertainty", ...
            "beerPipelineScreening"}
        liveSheet = {"beerPreprocessing","beerPLSCalibration", ...
            "beerInnerRelations","beerInfluenceDiagnostics"}
    end

    methods (TestClassSetup)
        function addSource(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function sourcesAreNarrativeScripts(testCase,sheetName)
            source = sheetFile(sheetName);
            testCase.assertTrue(isfile(source),'The readable lesson is missing.');
            contents = fileread(source);
            sections = regexp(contents,'(?m)^%%[^\r\n]*','match');

            testCase.verifyGreaterThanOrEqual(numel(sections),7);
            testCase.verifyLessThanOrEqual(numel(sections),10);
            testCase.verifyTrue(contains(lower(contents),'objectives'));
            testCase.verifyTrue(contains(lower(contents),'exercises'));
            testCase.verifyTrue(contains(contents,'Inspired by PLS_Toolbox dems/'));
            testCase.verifyTrue(contains(contents,'patworks.datasets.loadStudy("beer")'));
            testCase.verifyTrue(contains(contents,'Lars N'));
            testCase.verifyFalse(contains(contents,'loadPLSToolboxDemo'));
            testCase.verifyTrue(contains(contents,'onCleanup'));
            testCase.verifyEmpty(regexp(contents,'(?m)^\s*(clear\s+all|close\s+all|addpath\s*\(|cd\s*\()','once'));
            testCase.verifyEmpty(regexp(contents,'[A-Za-z]:[\\/]','once'));
            testCase.verifyEmpty(regexp(contents,'(?m)^function\s+learnResult\s*=','once'));
        end

        function liveScriptsTeachWithPublicData(testCase,liveSheet)
            contents = fileread(sheetFile(liveSheet));
            sections = regexp(contents,'(?m)^%\[text\] ## ','match');

            testCase.verifyTrue(startsWith(contents,'%[text] # '));
            testCase.verifyGreaterThanOrEqual(numel(sections),5);
            testCase.verifyLessThanOrEqual(numel(sections),8);
            testCase.verifyNotEmpty(regexp(contents,'(?m)^%\[text\] ## Exercises','once'));
            testCase.verifyTrue(contains(contents,'patworks.datasets.load("beer")'));
            testCase.verifyTrue(contains(contents,'Applied Spectroscopy'));
            testCase.verifyFalse(contains(contents,'loadPLSToolboxDemo'));
            testCase.verifyFalse(contains(contents,["onCleanup","restoreSession","learnFigures"]));
            testCase.verifyEmpty(regexp(contents,'(?m)^\s*(clear\s+all|close\s+all|addpath\s*\(|cd\s*\()','once'));
            testCase.verifyEmpty(regexp(contents,'[A-Za-z]:[\\/]','once'));
            testCase.verifyEmpty(regexp(contents,'(?m)^function\s','once'));
            testCase.verifyNotEmpty(regexp(contents, ['%\[appendix\]\{"version":"1.0"\}\s*%---\s*' ...
                '%\[metadata:view\]\s*%   data: \{"layout":"inline"\}\s*%---\s*$'],'once'));
        end
    end

    methods (Test,TestTags={'Integration','Learn'})
        function preprocessingRetainsReferencesAndUsesCalibrationFolds(testCase)
            w = runLiveSheet(testCase,"beerPreprocessing");

            testCase.verifyEqual(w.emsc.ReferenceSpectrum,mean(w.cal.X,1),AbsTol=1e-13);
            testCase.verifyEqual(double(w.calEMSC),w.emsc.transform(w.cal.X),AbsTol=1e-12);
            testCase.verifyEqual(double(w.testEMSC),w.emsc.transform(w.test.X),AbsTol=1e-12);
            testCase.verifyEqual(height(w.search.Results),18);
            testCase.verifyEqual(w.search.Execution.Method,"serial");
            testCase.verifyTrue(all(w.search.Results.Status=="passed"));
            testCase.verifyEqual(w.search.BestCV.TestCounts,ones(40,1));
            testCase.verifyLessThanOrEqual(max(vertcat(w.search.BestCV.TrainIndices{:})),40);
            testCase.verifyEqual(size(w.model.Steps{end}.XScores,1),40);
            testCase.verifyEqual(predict(w.model,w.test.X),w.testPrediction,AbsTol=1e-11);
            testCase.verifyEqual(w.learnResult.Metrics.TestRMSE, ...
                patworks.metrics.rmse(w.test.Y,w.testPrediction),AbsTol=1e-12);
        end

        function plsCalibrationMatchesIndependentFirstFoldAndTestScoring(testCase)
            w = runLiveSheet(testCase,"beerPLSCalibration");
            first = w.splits(1);
            count = w.search.BestNumComponents;
            prefix = patworks.Pipeline({ ...
                patworks.preprocessing.SavGol(Window=11,PolyOrder=2), ...
                patworks.preprocessing.MeanCenter()});
            model = patworks.Pipeline({prefix, ...
                patworks.regression.PLS(NumComponents=count,Scale=false)});
            fitted = model.fit(w.cal.X(first.TrainIndices,:),w.cal.Y(first.TrainIndices));
            expected = fitted.predict(w.cal.X(first.TestIndices,:));

            testCase.verifyEqual(w.oofPrediction(first.TestIndices),expected,AbsTol=2e-10);
            testCase.verifyEqual(w.testPrediction,w.model.predict(w.test.X),AbsTol=1e-12);
            testCase.verifyEqual(w.learnResult.Metrics.RMSECV, ...
                patworks.metrics.rmse(w.cal.Y,w.oofPrediction),AbsTol=1e-12);
            testCase.verifyEqual(w.learnResult.Metrics.RMSECV,w.search.BestScore,AbsTol=1e-10);
            testCase.verifyEqual(w.learnResult.Metrics.TestRMSE, ...
                patworks.metrics.rmse(w.test.Y,w.testPrediction),AbsTol=1e-12);
            testCase.verifyEqual(w.search.Execution.Method,"serial");
            testCase.verifyEqual(size(w.model.Steps{end}.XScores,1),40);
        end

        function innerRelationsRetainDeflationAndResponseScoreScaling(testCase)
            w = runLiveSheet(testCase,"beerInnerRelations");
            expected = patworks.inspector.plsInnerRelations( ...
                w.model,w.test.X,w.test.Y,YScoreMode="deflated");
            lengths = vecnorm(w.innerCalibration.ResponseLoadings,2,1);

            testCase.verifyEqual(w.innerTest.YScores,expected.YScores,AbsTol=1e-12);
            testCase.verifyEqual(w.unitCalibration.YScores, ...
                w.innerCalibration.YScores.*lengths,AbsTol=2e-10);
            testCase.verifyEqual(w.lv1Plot.Data.YScore,w.innerCalibration.YScores(:,1),AbsTol=1e-10);
            testCase.verifyEqual(w.testPlot.Data.YScore,w.innerTest.YScores(:,1),AbsTol=1e-10);
            % The calibration inner-relation slope is one by construction.
            testCase.verifyEqual([w.lv1Plot.Info.Slope,w.lv4Plot.Info.Slope],[1 1],AbsTol=2e-7);
            testCase.verifyEqual(size(w.model.Steps{end}.XScores,1),40);
            testCase.verifyEqual(w.learnResult.Metrics.IllustrativeComponents,4);
        end

        function influenceLinksActualBeerRowsAndRecoversDistances(testCase)
            w = runLiveSheet(testCase,"beerInfluenceDiagnostics");
            row = find(w.test.SampleID==w.worst);
            expected = patworks.inspector.modelContributions(w.model,w.test.X);

            testCase.verifyNumElements(row,1);
            testCase.verifyEqual(w.contributionPlot.Info.Total,expected.QResiduals(row),AbsTol=1e-10);
            testCase.verifyEqual(sum(w.contributionPlot.Data.Contribution), ...
                w.contributionPlot.Info.Total,AbsTol=1e-10);
            testCase.verifyEqual(sum(expected.QContributions,2),expected.QResiduals,AbsTol=1e-10);
            % No beer is removed: every sample stays on the map.
            testCase.verifyEqual(height(w.outlierPlot.Data),60);
            testCase.verifyEqual(height(w.cooksPlot.Data),40);
            testCase.verifyEqual(size(w.model.Steps{end}.XScores,1),40);
        end

        function predictionIntervalsUseProperTrainingOnlyAndExactConformalRank(testCase)
            sheet = executeSheet(testCase,"beerPredictionIntervals");
            residuals = sort(abs(sheet.ycal(sheet.IntervalCalibrationRows)- ...
                sheet.IntervalCalibrationPrediction));
            expectedRank = ceil((numel(residuals)+1)*.90);

            testCase.verifyEmpty(intersect(sheet.ProperRows,sheet.IntervalCalibrationRows));
            testCase.verifyEqual(sort([sheet.ProperRows;sheet.IntervalCalibrationRows]),(1:40).');
            testCase.verifyEqual(numel(sheet.ProperRows),30);
            testCase.verifyEqual(numel(sheet.IntervalCalibrationRows),10);
            testCase.verifyEqual(sheet.IntervalInfo.QuantileRank,expectedRank);
            testCase.verifyEqual(sheet.ConformalModel.CalibrationScores,residuals,AbsTol=1e-12);
            testCase.verifyEqual(sheet.IntervalUpper-sheet.TestPrediction, ...
                repmat(residuals(expectedRank),20,1),AbsTol=1e-12);
            testCase.verifyEqual(sheet.TestPrediction-sheet.IntervalLower, ...
                repmat(residuals(expectedRank),20,1),AbsTol=1e-12);
            testCase.verifyEqual(size(sheet.FittedModel.Steps{end}.XScores,1),30);
            testCase.verifyEqual(sheet.ProperSearch.Execution.Method,"serial");
            testCase.verifyFalse(sheet.Result.Metrics.ExchangeabilityEstablished);
        end

        function bootstrapUncertaintyCoversSupTResamplingModesAndFinite95JaB(testCase)
            sheet = executeSheet(testCase,"beerBootstrapUncertainty");
            reg = sheet.BootCase.RegressionCoefficients;

            testCase.verifyEqual(sheet.BootCase.NumValid,80);
            testCase.verifyEqual(sheet.BootWild.NumValid,80);
            testCase.verifyEqual(sheet.BootBlock.NumValid,80);
            testCase.verifyTrue(all(reg.SimultaneousUpper(:,1)-reg.SimultaneousLower(:,1) >= ...
                reg.Upper(:,1)-reg.Lower(:,1)-1e-12));
            testCase.verifyLessThanOrEqual(sheet.Result.Metrics.SimultaneousNonzeroChannels, ...
                sheet.Result.Metrics.PointwiseNonzeroChannels);
            testCase.verifyTrue(all(isfinite(sheet.JaBPrediction.Lower) & ...
                isfinite(sheet.JaBPrediction.Upper)));
            testCase.verifyTrue(all(sheet.JaBPrediction.Lower < sheet.JaBPrediction.Upper));
            testCase.verifyEqual(size(sheet.FittedModel.Steps{end}.XScores,1),40);
            testCase.verifyEqual(sheet.CalSearch.Execution.Method,"serial");
        end

        function pipelineScreeningProvesOrderPhysicsSweetSpotAndReconstructionParity(testCase)
            sheet = executeSheet(testCase,"beerPipelineScreening");
            metrics = sheet.Result.Metrics;

            testCase.verifyEqual(sheet.Screening.Execution.Method,"serial");
            testCase.verifyEqual(nnz(sheet.KeepMask),464);
            testCase.verifyTrue(all(sheet.Xcal(:,sheet.KeepMask) < 2.5,'all'));
            testCase.verifyLessThan(metrics.OrderBMinRMSECV,metrics.OrderAMinRMSECV);
            testCase.verifyLessThan(metrics.OrderBMinRMSECV,metrics.CutFirstMinRMSECV);
            testCase.verifyGreaterThan(metrics.BoundaryMaxDiff,1e-4);
            testCase.verifyLessThanOrEqual(metrics.InteriorMaxDiff,1e-15);
            testCase.verifyLessThanOrEqual(metrics.SelectedRatio,1.25);
            testCase.verifyGreaterThan(metrics.MinRMSECVRatio,1.25);
            testCase.verifyLessThan(metrics.SelectedComponents,metrics.MinRMSECVLVs);
            testCase.verifyLessThanOrEqual(metrics.RMSECParityDelta,1e-13);
            testCase.verifyLessThanOrEqual(metrics.RMSECVParityDelta,1e-13);
            testCase.verifyEqual(size(sheet.FittedModel.Steps{end}.XScores,1),40);
            testCase.verifyEqual(sheet.TestPrediction, ...
                sheet.FittedModel.predict(sheet.Xtest,Metadata=struct('XAxis',sheet.AxisValues)),AbsTol=1e-13);
        end
    end
end

function source = sheetFile(name)
    root = fileparts(fileparts(mfilename('fullpath')));
    source = fullfile(root,'examples','learn',name+".m");
end

function sheet = executeSheet(testCase,name)
    originalFigures = findall(groot,'Type','figure');
    visibility = get(groot,'DefaultFigureVisible');
    visibilityCleanup = onCleanup(@()set(groot,'DefaultFigureVisible',visibility)); %#ok<NASGU>
    testCase.addTeardown(@()closeCreated(originalFigures));
    set(groot,'DefaultFigureVisible','off');
    sentinel = figure(Visible="off",Name="Caller figure must remain open");
    sentinel.UserData = "untouched";
    originalPath = path;
    originalStream = RandStream.getGlobalStream;
    originalState = originalStream.State;
    source = sheetFile(name);
    testCase.assertTrue(isfile(source),'The readable lesson is missing.');
    run(char(source));
    testCase.verifyEqual(path,originalPath);
    testCase.verifySameHandle(RandStream.getGlobalStream,originalStream);
    testCase.verifyEqual(originalStream.State,originalState);
    testCase.verifyTrue(isgraphics(sentinel));
    testCase.verifyEqual(sentinel.UserData,"untouched");
    testCase.verifyEqual(string(learnResult.Name),name);
    testCase.verifyEqual(string(learnResult.Status),"passed");
    testCase.verifySize(Xcal,[40 926]);
    testCase.verifySize(Xtest,[20 926]);
    testCase.verifyEqual(learnResult.Metrics.CalibrationRows,40);
    testCase.verifyEqual(learnResult.Metrics.TestRows,20);
    testCase.verifyTrue(all(structfun(@isscalar,learnResult.Metrics)));
    portable = string(jsonencode(learnResult.Metrics));
    testCase.verifyFalse(contains(portable,"SourceFile"));
    testCase.verifyEmpty(regexp(char(portable),'[A-Za-z]:[\\/]','once'));
    testCase.verifyTrue(all(isgraphics(learnFigures)));
    fontObjects = findall(learnFigures,'-property','FontName');
    testCase.verifyTrue(all(string(get(fontObjects,'FontName'))=="Helvetica"));
    fontSizeObjects = findall(learnFigures,'-property','FontSize');
    fontSizes = cell2mat(get(fontSizeObjects,'FontSize'));
    testCase.verifyEqual(fontSizes,14*ones(size(fontSizes)));
    sheet = struct('Result',learnResult,'Xcal',Xcal,'ycal',ycal, ...
        'Xtest',Xtest,'ytest',ytest,'FittedModel',fittedModel);
    switch name
        case "beerPredictionIntervals"
            sheet.ProperRows = properRows;
            sheet.IntervalCalibrationRows = intervalCalibrationRows;
            sheet.IntervalCalibrationPrediction = intervalCalibrationPrediction;
            sheet.ProperSearch = properSearch; sheet.ConformalModel = conformalModel;
            sheet.IntervalLower = intervalLower; sheet.IntervalUpper = intervalUpper;
            sheet.TestPrediction = testPrediction; sheet.IntervalInfo = intervalInfo;
        case "beerBootstrapUncertainty"
            sheet.CalSearch = calSearch;
            sheet.BootCase = bootCase;
            sheet.BootWild = bootWild;
            sheet.BootBlock = bootBlock;
            sheet.JaBPrediction = jabPrediction;
            sheet.TestPrediction = testPrediction;
        case "beerPipelineScreening"
            sheet.KeepMask = keepMask;
            sheet.AxisValues = axisValues;
            sheet.Screening = screening;
            sheet.TestPrediction = testPrediction;
    end
end

function w = runLiveSheet(testCase,name)
    originalFigures = findall(groot,'Type','figure');
    visibility = get(groot,'DefaultFigureVisible');
    testCase.addTeardown(@()set(groot,'DefaultFigureVisible',visibility));
    testCase.addTeardown(@()closeCreated(originalFigures));
    set(groot,'DefaultFigureVisible','off');
    originalPath = path;
    originalStream = RandStream.getGlobalStream;
    originalState = originalStream.State;
    source = sheetFile(name);
    testCase.assertTrue(isfile(source),'The readable lesson is missing.');
    w = sheetWorkspace(source);
    created = setdiff(findall(groot,'Type','figure'),originalFigures);
    testCase.verifyEqual(path,originalPath);
    testCase.verifySameHandle(RandStream.getGlobalStream,originalStream);
    testCase.verifyEqual(originalStream.State,originalState);
    testCase.verifyEqual(string(w.learnResult.Name),name);
    testCase.verifyEqual(string(w.learnResult.Status),"passed");
    testCase.verifySize(w.cal.X,[40 926]);
    testCase.verifySize(w.test.X,[20 926]);
    testCase.verifyEqual(w.learnResult.Metrics.CalibrationRows,40);
    testCase.verifyEqual(w.learnResult.Metrics.TestRows,20);
    testCase.verifyTrue(all(structfun(@isscalar,w.learnResult.Metrics)));
    portable = string(jsonencode(w.learnResult.Metrics));
    testCase.verifyFalse(contains(portable,"SourceFile"));
    testCase.verifyEmpty(regexp(char(portable),'[A-Za-z]:[\\/]','once'));
    testCase.verifyTrue(all(isgraphics(w.learnResult.Figures,'figure')));
    testCase.verifyEqual(numel(w.learnResult.Figures),numel(created));
    testCase.verifyTrue(all(ismember(w.learnResult.Figures,created)));
end

function sheetVariables = sheetWorkspace(sheetSource)
    % Run a Learn sheet in this workspace and return every variable it leaves.
    run(sheetSource);
    sheetNames = setdiff(who,{'sheetSource'});
    sheetVariables = struct();
    for sheetIndex = 1:numel(sheetNames)
        sheetVariables.(sheetNames{sheetIndex}) = eval(sheetNames{sheetIndex});
    end
end

function closeCreated(original)
    figures = findall(groot,'Type','figure');
    for index=1:numel(figures)
        if ~any(figures(index)==original), delete(figures(index)); end
    end
end
