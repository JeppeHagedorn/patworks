classdef LearnBeerSheetsTest < matlab.unittest.TestCase
    %LearnBeerSheetsTest - Verify the beer lessons and their calibration references

    properties (TestParameter)
        liveSheetName = {"beerPredictionIntervals","beerBootstrapUncertainty", ...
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
        function liveScriptsTeachWithPublicData(testCase,liveSheet)
            contents = fileread(sheetFile(liveSheet));
            sections = regexp(contents, '(?m)^%\[text\] ## (?!Recap\s*$)', 'match');  % lesson sections; the Recap is outline

            testCase.verifyTrue(startsWith(contents,'%[text] # '));
            testCase.verifyGreaterThanOrEqual(numel(sections),5);
            testCase.verifyLessThanOrEqual(numel(sections),8);
            testCase.verifyNotEmpty(regexp(contents,'(?m)^%\[text\] ## Try this','once'));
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

        function liveSheetsAreStructuredLiveScripts(testCase,liveSheetName)
            source = sheetFile(liveSheetName);
            testCase.assertTrue(isfile(source),'The Live Script is missing.');
            contents = fileread(source);
            sections = regexp(contents, '(?m)^%\[text\] ## (?!Recap\s*$)', 'match');  % lesson sections; the Recap is outline

            testCase.verifyGreaterThanOrEqual(numel(sections),5);
            testCase.verifyLessThanOrEqual(numel(sections),10);
            testCase.verifyTrue(startsWith(contents,'%[text] # '));
            testCase.verifyTrue(contains(contents,'%[text] ## Try this'));
            testCase.verifyTrue(contains(contents,'patworks.datasets.load("beer")'));
            testCase.verifyTrue(contains(contents,'Lars N'));
            testCase.verifyTrue(contains(contents,'%[appendix]{"version":"1.0"}'));
            testCase.verifyFalse(contains(contents,'onCleanup'));
            testCase.verifyEmpty(regexp(contents,'(?m)^\s*(clear\s+all|close\s+all|addpath\s*\(|cd\s*\()','once'));
            testCase.verifyEmpty(regexp(contents,'[A-Za-z]:[\\/]','once'));
            testCase.verifyEmpty(regexp(contents,'(?m)^function\s','once'));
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

            % The text says that the drawn T^2 line is the limit for new
            % beers and that the limit for the calibration beers is lower.
            % Tracy, Young and Mason (1992) for 40 beers and 4 LVs, computed
            % with SciPy: A(n^2-1)/(n(n-A))*Finv(0.95;A,n-A) and
            % (n-1)^2/n*Betainv(0.95;A/2,(n-A-1)/2).
            info = w.outlierPlot.Info;
            testCase.verifyEqual(info.T2Limit,11.697271718466,RelTol=1e-6);
            testCase.verifyEqual(info.T2CalibrationLimit,8.817277853322,RelTol=1e-6);
            isCalibration = w.d.Samples.Role=="calibration";
            testCase.verifyEqual(nnz(isCalibration),40);
            t2 = w.outlierPlot.Data.T2(isCalibration);
            q = w.outlierPlot.Data.Q(isCalibration);
            fprintf(['beerInfluenceDiagnostics: of 40 calibration beers %d above the Q limit, ' ...
                '%d above the drawn T2 line, %d above the calibration T2 limit\n'], ...
                nnz(q>info.QLimit),nnz(t2>info.T2Limit),nnz(t2>info.T2CalibrationLimit));
        end

        function predictionIntervalsUseProperTrainingOnlyAndExactConformalRank(testCase)
            sheet = executeLiveSheet(testCase,"beerPredictionIntervals");
            proper = sheet.Split.TrainIndices;
            calibration = sheet.Split.TestIndices;
            residuals = sort(abs(sheet.Calib.Y-sheet.Model.predict(sheet.Calib.X)));
            expectedRank = ceil((numel(residuals)+1)*.90);

            testCase.verifyEmpty(intersect(proper,calibration));
            testCase.verifyEqual(sort([proper;calibration]),(1:40).');
            testCase.verifyEqual(sheet.Proper.X,sheet.Cal.X(proper,:));
            testCase.verifyEqual(sheet.Calib.X,sheet.Cal.X(calibration,:));
            testCase.verifyEqual(numel(proper),30);
            testCase.verifyEqual(numel(calibration),10);
            testCase.verifyEqual(sheet.Info.QuantileRank,expectedRank);
            testCase.verifyEqual(sheet.Conformal.CalibrationScores,residuals,AbsTol=1e-12);
            testCase.verifyEqual(sheet.Upper-sheet.Prediction, ...
                repmat(residuals(expectedRank),20,1),AbsTol=1e-12);
            testCase.verifyEqual(sheet.Prediction-sheet.Lower, ...
                repmat(residuals(expectedRank),20,1),AbsTol=1e-12);
            testCase.verifyEqual(size(sheet.Model.Steps{end}.XScores,1),30);
            testCase.verifyEqual(sheet.Search.Execution.Method,"serial");
            testCase.verifyTrue(sheet.Info95.Unbounded);
            testCase.verifyFalse(sheet.Result.Metrics.ExchangeabilityEstablished);
        end

        function bootstrapUncertaintyCoversSupTResamplingModesAndFinite95JaB(testCase)
            sheet = executeLiveSheet(testCase,"beerBootstrapUncertainty");
            reg = sheet.Boot.RegressionCoefficients;
            jab = sheet.Boot.QueryPrediction;

            testCase.verifyEqual(sheet.Boot.NumValid,80);
            testCase.verifyEqual(sheet.BootWild.NumValid,80);
            testCase.verifyEqual(sheet.BootBlock.NumValid,80);
            testCase.verifyTrue(all(reg.SimultaneousUpper(:,1)-reg.SimultaneousLower(:,1) >= ...
                reg.Upper(:,1)-reg.Lower(:,1)-1e-12));
            testCase.verifyLessThanOrEqual(sheet.Result.Metrics.SimultaneousNonzeroChannels, ...
                sheet.Result.Metrics.PointwiseNonzeroChannels);
            testCase.verifyTrue(all(isfinite(jab.Lower) & isfinite(jab.Upper)));
            testCase.verifyTrue(all(jab.Lower < jab.Upper));
            testCase.verifyEqual(jab.Nominal,sheet.Model.predict(sheet.Test.X),AbsTol=1e-10);
            testCase.verifyEqual(size(sheet.Model.Steps{end}.XScores,1),40);
            testCase.verifyEqual(sheet.Search.Execution.Method,"serial");
        end

        function pipelineScreeningProvesOrderPhysicsSweetSpotAndReconstructionParity(testCase)
            sheet = executeLiveSheet(testCase,"beerPipelineScreening");
            metrics = sheet.Result.Metrics;

            testCase.verifyEqual(sheet.Screening.Execution.Method,"serial");
            testCase.verifyEqual(nnz(sheet.Keep),464);
            testCase.verifyTrue(all(sheet.Cal.X(:,sheet.Keep) < 2.5,'all'));
            testCase.verifyLessThan(metrics.OrderBMinRMSECV,metrics.OrderAMinRMSECV);
            testCase.verifyLessThan(metrics.OrderBMinRMSECV,metrics.CutFirstMinRMSECV);
            testCase.verifyGreaterThan(metrics.BoundaryMaxDiff,1e-4);
            testCase.verifyLessThanOrEqual(metrics.InteriorMaxDiff,1e-15);
            testCase.verifyLessThanOrEqual(metrics.SelectedRatio,1.25);
            testCase.verifyGreaterThan(metrics.MinRMSECVRatio,1.25);
            testCase.verifyLessThan(metrics.SelectedComponents,metrics.MinRMSECVLVs);
            testCase.verifyLessThanOrEqual(metrics.RMSECParityDelta,1e-13);
            testCase.verifyLessThanOrEqual(metrics.RMSECVParityDelta,1e-13);
            testCase.verifyEqual(size(sheet.Model.Steps{end}.XScores,1),40);
            testCase.verifyEqual(sheet.TestPrediction,sheet.Model.predict(sheet.Test),AbsTol=1e-13);
        end
    end
end

function source = sheetFile(name)
    root = fileparts(fileparts(mfilename('fullpath')));
    source = fullfile(root,'examples','learn',name+".m");
end

function sheet = executeLiveSheet(testCase,name)
    % Run a plain-text Live Script in this function workspace and check that
    % it leaves the caller's path, random stream and figures alone.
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
    testCase.assertTrue(isfile(source),'The Live Script is missing.');
    run(char(source));
    % Read the sheet's variables dynamically, so that names which are also
    % functions resolve to the variables the script created.
    created = who;
    ws = struct();
    for index = 1:numel(created)
        ws.(created{index}) = eval(created{index});
    end
    testCase.verifyEqual(path,originalPath);
    testCase.verifySameHandle(RandStream.getGlobalStream,originalStream);
    testCase.verifyEqual(originalStream.State,originalState);
    testCase.verifyTrue(isgraphics(sentinel));
    testCase.verifyEqual(sentinel.UserData,"untouched");
    result = ws.learnResult;
    testCase.verifyEqual(string(result.Name),name);
    testCase.verifyEqual(string(result.Status),"passed");
    testCase.verifySize(ws.cal.X,[40 926]);
    testCase.verifySize(ws.test.X,[20 926]);
    testCase.verifyEqual(result.Metrics.CalibrationRows,40);
    testCase.verifyEqual(result.Metrics.TestRows,20);
    testCase.verifyTrue(all(structfun(@isscalar,result.Metrics)));
    portable = string(jsonencode(result.Metrics));
    testCase.verifyFalse(contains(portable,"SourceFile"));
    testCase.verifyEmpty(regexp(char(portable),'[A-Za-z]:[\\/]','once'));
    sheet = struct('Result',result,'Cal',ws.cal,'Test',ws.test,'Model',ws.model,'Search',[]);
    switch name
        case "beerPredictionIntervals"
            sheet.Search = ws.search; sheet.Split = ws.holdout;
            sheet.Proper = ws.proper; sheet.Calib = ws.calib; sheet.Conformal = ws.conformal;
            sheet.Lower = ws.low; sheet.Upper = ws.high; sheet.Prediction = ws.prediction;
            sheet.Info = ws.rankInfo; sheet.Info95 = ws.rankInfo95;
        case "beerBootstrapUncertainty"
            sheet.Search = ws.search; sheet.Boot = ws.boot;
            sheet.BootWild = ws.bootWild; sheet.BootBlock = ws.bootBlock;
        case "beerPipelineScreening"
            sheet.Keep = ws.keep; sheet.Screening = ws.screening;
            sheet.TestPrediction = ws.testPrediction;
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
