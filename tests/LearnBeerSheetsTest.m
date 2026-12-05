classdef LearnBeerSheetsTest < matlab.unittest.TestCase
    %LearnBeerSheetsTest - Verify the beer lessons and their calibration references

    properties (TestParameter)
        sheetName = {"beerPreprocessing","beerPLSCalibration", ...
            "beerInnerRelations","beerInfluenceDiagnostics", ...
            "beerPredictionIntervals","beerBootstrapUncertainty", ...
            "beerPipelineScreening"}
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
    end

    methods (Test,TestTags={'Integration','Learn'})
        function preprocessingRetainsReferencesAndUsesCalibrationFolds(testCase)
            sheet = executeSheet(testCase,"beerPreprocessing");
            emsc = sheet.PreprocessingModels{3};

            testCase.verifyEqual(emsc.ReferenceSpectrum,mean(sheet.Xcal,1),AbsTol=1e-13);
            testCase.verifyEqual(sheet.ReferenceAfterPrediction,sheet.ReferenceBeforePrediction,AbsTol=0);
            testCase.verifyEqual(sheet.ProcessedCalibration{3},emsc.transform(sheet.Xcal),AbsTol=1e-12);
            testCase.verifyEqual(sheet.Search.Execution.Method,"serial");
            testCase.verifyTrue(all(sheet.Search.Results.Status=="passed"));
            testCase.verifyEqual(sheet.FittedModel.predict(sheet.Xtest),sheet.TestPrediction,AbsTol=1e-11);
            testCase.verifyEqual(sheet.Search.BestCV.TestCounts,ones(40,1));
            testCase.verifyLessThanOrEqual(max(vertcat(sheet.Search.BestCV.TrainIndices{:})),40);
            testCase.verifyEqual(sheet.Result.Metrics.TestRMSE, ...
                patworks.metrics.rmse(sheet.ytest,sheet.TestPrediction),AbsTol=1e-12);
        end

        function plsCalibrationMatchesIndependentFirstFoldAndTestScoring(testCase)
            sheet = executeSheet(testCase,"beerPLSCalibration");
            first = sheet.Splits(1);
            count = sheet.Search.BestNumComponents;
            prefix = patworks.Pipeline({ ...
                patworks.preprocessing.SavGol(Window=11,PolyOrder=2), ...
                patworks.preprocessing.StandardScaler(WithStd=false)});
            model = patworks.Pipeline({prefix, ...
                patworks.regression.PLS(NumComponents=count,Scale=false)});
            fitted = model.fit(sheet.Xcal(first.TrainIndices,:),sheet.ycal(first.TrainIndices));
            expected = fitted.predict(sheet.Xcal(first.TestIndices,:));

            testCase.verifyEqual(sheet.OOFPrediction(first.TestIndices),expected,AbsTol=2e-10);
            testCase.verifyEqual(sheet.TestPrediction,sheet.FittedModel.predict(sheet.Xtest),AbsTol=1e-12);
            testCase.verifyEqual(sheet.Result.Metrics.PooledOOFRMSE, ...
                patworks.metrics.rmse(sheet.ycal,sheet.OOFPrediction),AbsTol=1e-12);
            testCase.verifyEqual(sheet.Result.Metrics.TestRMSE, ...
                patworks.metrics.rmse(sheet.ytest,sheet.TestPrediction),AbsTol=1e-12);
            testCase.verifyEqual(sheet.Search.Execution.Method,"serial");
            testCase.verifyEqual(size(sheet.FittedModel.Steps{end}.XScores,1),40);
        end

        function innerRelationsRetainDeflationAndResponseScoreScaling(testCase)
            sheet = executeSheet(testCase,"beerInnerRelations");
            expected = patworks.inspector.plsInnerRelations( ...
                sheet.FittedModel,sheet.Xtest,sheet.ytest,YScoreMode="deflated");
            lengths = vecnorm(sheet.InnerCalibration.ResponseLoadings,2,1);
            display = sheet.InnerView.getData();

            testCase.verifyEqual(sheet.InnerTest.YScores,expected.YScores,AbsTol=1e-12);
            testCase.verifyEqual(sheet.UnitCalibration.YScores, ...
                sheet.InnerCalibration.YScores.*lengths,AbsTol=2e-10);
            testCase.verifyEqual([display.Test.Statistics.Slope], ...
                [display.Calibration.Statistics.Slope],AbsTol=0);
            testCase.verifyEqual([display.Calibration.Statistics.Slope],ones(1,4),AbsTol=2e-7);
            testCase.verifyEqual(sheet.Result.Metrics.IllustrativeComponents,4);
            testCase.verifyTrue(sheet.Result.Metrics.ObservedYRequired);
        end

        function influenceLinksActualBeerRowsAndRecoversDistances(testCase)
            sheet = executeSheet(testCase,"beerInfluenceDiagnostics");
            selected = sheet.SelectedContributions;
            expected = patworks.inspector.modelContributions(sheet.FittedModel,sheet.Xtest);

            testCase.verifyEqual(sum(selected.QContributions,2),selected.QResiduals,AbsTol=1e-11);
            testCase.verifyEqual(sum(selected.T2Contributions,2),selected.HotellingT2,AbsTol=1e-10);
            testCase.verifyEqual(selected.RawSpectra,sheet.Xtest(selected.OriginalRows,:),AbsTol=0);
            testCase.verifyEqual(selected.QResiduals,expected.QResiduals(selected.OriginalRows),AbsTol=1e-12);
            testCase.verifyEqual(selected.Cohort,repmat("test",numel(selected.OriginalRows),1));
            testCase.verifyEmpty(selected.Thresholds);
            testCase.verifyEqual(size(sheet.FittedModel.XScores,1),40);
            testCase.verifyFalse(sheet.Result.Metrics.TestSamplesRemoved);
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
    source = fullfile(root,'examples','learn','source',name+".m");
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
        case "beerPreprocessing"
            sheet.PreprocessingModels = preprocessingModels;
            sheet.ProcessedCalibration = processedCalibration;
            sheet.ReferenceBeforePrediction = referenceBeforePrediction;
            sheet.ReferenceAfterPrediction = referenceAfterPrediction;
            sheet.Search = search;
            sheet.TestPrediction = testPrediction;
        case "beerPLSCalibration"
            sheet.Search = search; sheet.Splits = splits;
            sheet.OOFPrediction = oofPrediction; sheet.TestPrediction = testPrediction;
        case "beerInnerRelations"
            sheet.InnerCalibration = innerCalibration; sheet.InnerTest = innerTest;
            sheet.UnitCalibration = unitCalibration; sheet.InnerView = innerView;
        case "beerInfluenceDiagnostics"
            sheet.SelectedContributions = selectedContributions;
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

function closeCreated(original)
    figures = findall(groot,'Type','figure');
    for index=1:numel(figures)
        if ~any(figures(index)==original), delete(figures(index)); end
    end
end
