classdef LearnMixtureSheetsTest < matlab.unittest.TestCase
    %LearnMixtureSheetsTest - Verify the blend-composition and robust-calibration lessons
    %   blendCompositionWithoutCalibration estimates simulated blend fractions
    %   with direct and indirect IOT, PACLS and PLS; cornRobustCalibration
    %   plants gross errors in the corn moisture calibration and compares PLS
    %   with RobustPLS and HuberPLS. The structure tests read the sheet text.
    %   The integration tests run the sheets and check properties that hold
    %   by construction (closure, the noise-limited scale estimate, PACLS
    %   with the true interferent shape, residual shapes without recipes
    %   equal to CLS, planted errors found by the diagnostic that measures
    %   them), not the exact numbers. demoCalibrationFree is checked on the
    %   same properties.

    properties (TestParameter)
        sheet = {"blendCompositionWithoutCalibration", "cornRobustCalibration"}
    end

    methods (TestClassSetup)
        function addSource(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function sheetsAreStructuredLiveScripts(testCase, sheet)
            contents = fileread(sheetFile(sheet));
            sections = regexp(contents, '(?m)^%\[text\] ## (?!Recap\s*$)', 'match');  % lesson sections; the Recap is outline

            testCase.verifyTrue(startsWith(contents, '%[text] # '));
            testCase.verifyGreaterThanOrEqual(numel(sections), 5);
            testCase.verifyLessThanOrEqual(numel(sections), 10);
            testCase.verifyNotEmpty(regexp(contents, '(?m)^%\[text\] ## Try this', 'once'));
            testCase.verifyTrue(contains(contents, "learnResult = struct('Name', """ + sheet + """"));
            testCase.verifyFalse(contains(contents, ["onCleanup", "restoreSession", "learnFigures", ...
                "loadStudy(", "rng("]));
            testCase.verifyEmpty(regexp(contents, '(?m)^\s*(clear\s+all|close\s+all|addpath\s*\(|cd\s*\()', 'once'));
            testCase.verifyEmpty(regexp(contents, '[A-Za-z]:[\\/]', 'once'));
            testCase.verifyEmpty(regexp(contents, '(?m)^function\s', 'once'));
            testCase.verifyNotEmpty(regexp(contents, ['%\[appendix\]\{"version":"1.0"\}\s*%---\s*' ...
                '%\[metadata:view\]\s*%   data: \{"layout":"inline"\}\s*%---\s*$'], 'once'));
        end

        function blendSheetSaysTheDataAreSimulated(testCase)
            contents = fileread(sheetFile("blendCompositionWithoutCalibration"));
            intro = extractBefore(contents, '%[text:tableOfContents]');
            testCase.verifyTrue(contains(intro, "simulated", IgnoreCase=true));
            testCase.verifyTrue(contains(contents, 'RandStream("twister", Seed='));
            testCase.verifyTrue(contains(contents, 'Algorithm="iot"'));
            testCase.verifyTrue(contains(contents, 'EstimateScale=true'));
            testCase.verifyTrue(contains(contents, 'NumResidualComponents=1'));
        end

        function cornSheetLoadsTheStudy(testCase)
            contents = fileread(sheetFile("cornRobustCalibration"));
            testCase.verifyTrue(contains(contents, 'patworks.datasets.load("corn")'));
            testCase.verifyTrue(contains(contents, 'Statistic="cooks"'));
            testCase.verifyTrue(contains(contents, ["RobustPLS(", "HuberPLS("]));
        end
    end

    methods (Test, TestTags = {'Integration', 'Learn'})
        function blendSheetMethodsKeepTheirGuarantees(testCase)
            w = runSheet(testCase, "blendCompositionWithoutCalibration");
            metrics = w.learnResult.Metrics;
            n = w.fixedTest.NumSamples;

            % IOT returns nonnegative fractions that sum to one, with or
            % without the free scale and even when water is not modelled.
            for fractions = {w.fractions, w.biased, w.scaledFractions, w.wetFractions}
                testCase.verifyGreaterThanOrEqual(min(fractions{1}, [], 'all'), 0);
                testCase.verifyEqual(sum(fractions{1}, 2), ones(n, 1), AbsTol=1e-10);
            end

            % EstimateScale recovers the simulated pathlength. For interior
            % fractions the scale is sum(b) of the least-squares fit
            % b = x*pinv(S), so its standard deviation is
            % noise*sqrt(1'*inv(S*S')*1) (about 6e-4 for noise 0.002);
            % eight standard deviations bound the largest of 50 errors.
            sd = w.noise * sqrt(ones(1, 4) / (w.pure * w.pure.') * ones(4, 1));
            testCase.verifyLessThan(max(abs(w.scaledDetail.Scale - w.testPath)), 8 * sd);
            testCase.verifyEqual(metrics.MaxScaleError, max(abs(w.scaledDetail.Scale - w.testPath)));
            testCase.verifyLessThan(metrics.EstimateScaleRMSEP, 0.5 * metrics.ClosureOnlyRMSEP);

            % PACLS with the true water shape removes the interferent bias.
            testCase.verifyLessThan(metrics.WaterPACLSRMSEP, 0.2 * metrics.WaterCLSRMSEP);
            testCase.verifyLessThan(metrics.WaterPACLSRMSEP, 0.2 * metrics.WaterIOTRMSEP);
            testCase.verifyEqual(metrics.WaterPACLSRMSEP, ...
                patworks.metrics.rmse(w.wetTest.Y, w.paclsFractions), AbsTol=1e-12);

            % Residual shapes without recipes are orthogonal to the pure
            % spectra and change nothing; with recipes they find the water.
            testCase.verifyLessThan(norm(w.blind.ResidualShapes * w.pure.'), 1e-8 * norm(w.pure));
            testCase.verifyEqual(w.blindAmounts, w.clsAmounts, AbsTol=1e-8);
            testCase.verifyGreaterThan(metrics.ResidualShapeWithRecipesCosine, ...
                metrics.ResidualShapeWithoutRecipesCosine);
            testCase.verifyLessThan(metrics.ResidualShapeWithRecipesRMSEP, ...
                0.5 * metrics.ResidualShapeWithoutRecipesRMSEP);

            % The learning curve uses nested subsets of the wet pool only.
            testCase.verifyEqual(w.counts, [5; 10; 20; 40]);
            testCase.verifyEqual(w.wetPool.NumSamples, 40);
            testCase.verifySize(w.curve, [4 3]);
            testCase.verifyTrue(all(isfinite(w.curve) & w.curve > 0, 'all'));
            verifyResult(testCase, w, "blendCompositionWithoutCalibration", 4);
        end

        function cornPlantedErrorsAreFound(testCase)
            w = runSheet(testCase, "cornRobustCalibration");
            metrics = w.learnResult.Metrics;

            testCase.verifyEqual([metrics.CalibrationRows, metrics.TestRows], [60 20]);
            testCase.verifyEqual(string(w.test.SampleID), string(w.m5.SampleID(4:4:80)));
            testCase.verifyEqual(w.test.X, w.m5.X(4:4:80, :));

            % Only the planted rows differ from the clean calibration.
            testCase.verifyEqual(find(any(w.dirty.X ~= w.cal.X, 2)), sort([w.scaledRow; w.spikedRow]));
            testCase.verifyEqual(find(w.dirty.Y ~= w.cal.Y), sort([w.dry; w.wet]));
            testCase.verifyEqual(w.dirty.Y([w.dry w.wet]), w.cal.Y([w.wet w.dry]));

            % Every planted error is flagged, each by the diagnostic that
            % measures it: wrong references by Cook's distance, the spike by
            % Q, the multiplied spectrum by Hotelling T^2.
            testCase.verifyTrue(all(ismember(w.plantedRows, w.flagged)));
            testCase.verifyEqual(metrics.PlantedFlagged, 4);
            testCase.verifyTrue(all(w.cooks.Data.OutsideLimit([w.dry w.wet])));
            testCase.verifyGreaterThan(w.map.Data.Q(w.spikedRow), w.map.Info.QLimit);
            testCase.verifyGreaterThan(w.map.Data.T2(w.scaledRow), w.map.Info.T2Limit);

            % The drawn T^2 line is the limit for new samples; the limit of
            % the calibration samples is lower, so chance alone puts a
            % calibration sample beyond the line less than 1 time in 20.
            % Tracy, Young and Mason (1992) for 60 samples and 7 LVs,
            % computed with SciPy.
            info = w.map.Info;
            testCase.verifyEqual(info.T2Limit, 17.334531265376, RelTol=1e-6);
            testCase.verifyEqual(info.T2CalibrationLimit, 13.217071393437, RelTol=1e-6);
            fprintf(['cornRobustCalibration: of 60 calibration samples %d above the Q limit, ' ...
                '%d above the drawn T2 line, %d above the calibration T2 limit\n'], ...
                nnz(w.map.Data.Q > info.QLimit), nnz(w.map.Data.T2 > info.T2Limit), ...
                nnz(w.map.Data.T2 > info.T2CalibrationLimit));

            testCase.verifyGreaterThan(metrics.ContaminatedPLSRMSEP, metrics.CleanPLSRMSEP);
            testCase.verifyNumElements(w.robust.InlierMask, 60);
            testCase.verifyNumElements(w.huber.TrainingWeights, 60);
            rmsep = [metrics.CleanPLSRMSEP, metrics.ContaminatedPLSRMSEP, ...
                metrics.ContaminatedRobustPLSRMSEP, metrics.ContaminatedHuberPLSRMSEP, ...
                metrics.ScreenedPLSRMSEP, metrics.CleanRobustPLSRMSEP, metrics.CleanHuberPLSRMSEP];
            testCase.verifyTrue(all(isfinite(rmsep) & rmsep > 0));
            verifyResult(testCase, w, "cornRobustCalibration", 4);
        end
    end

    methods (Test, TestTags = {'Graphics', 'Demos'})
        function calibrationFreeDemoKeepsItsGuarantees(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'examples')));
            before = findall(groot, 'Type', 'figure');
            testCase.addTeardown(@() delete(setdiff(findall(groot, 'Type', 'figure'), before)));

            result = demoCalibrationFree(Visible="off", PauseBetweenSteps=false);
            metrics = result.Metrics;
            testCase.verifyNumElements(result.Figures, 3);
            testCase.verifyLessThan(metrics.EstimateScaleRMSEP, 0.5 * metrics.ClosureOnlyRMSEP);
            testCase.verifyLessThan(metrics.LargestScaleError, 0.005);
            testCase.verifyLessThan(metrics.WaterPACLSRMSEP, 0.2 * metrics.WaterCLSRMSEP);
            testCase.verifyTrue(all(isfinite([metrics.IndirectIOTRMSEP, metrics.PLSRMSEP])));
        end
    end
end

function verifyResult(testCase, w, name, figureCount)
    result = w.learnResult;
    testCase.verifyEqual(string(result.Name), name);
    testCase.verifyEqual(string(result.Status), "passed");
    testCase.verifyNumElements(result.Figures, figureCount);
    testCase.verifyTrue(all(isgraphics(result.Figures, 'figure')));
    names = fieldnames(result.Metrics);
    for index = 1:numel(names)
        value = result.Metrics.(names{index});
        numeric = (isnumeric(value) || islogical(value)) && isscalar(value) && isreal(value) && isfinite(value);
        text = isstring(value) && isscalar(value) && ~ismissing(value);
        testCase.verifyTrue(numeric || text, names{index} + " must be a finite scalar or scalar text.");
    end
    testCase.verifyNotEmpty(jsonencode(result.Metrics));
end

function w = runSheet(testCase, name)
    % Run the sheet and return its variables; the caller's path, random
    % stream and figures must be left alone.
    originalFigures = findall(groot, 'Type', 'figure');
    visibility = get(groot, 'DefaultFigureVisible');
    testCase.addTeardown(@() set(groot, 'DefaultFigureVisible', visibility));
    testCase.addTeardown(@() closeCreated(originalFigures));
    set(groot, 'DefaultFigureVisible', 'off');
    originalPath = path;
    originalStream = RandStream.getGlobalStream;
    originalState = originalStream.State;

    w = sheetWorkspace(sheetFile(name));

    testCase.verifyEqual(path, originalPath);
    testCase.verifySameHandle(RandStream.getGlobalStream, originalStream);
    testCase.verifyEqual(originalStream.State, originalState);
    created = setdiff(findall(groot, 'Type', 'figure'), originalFigures);
    testCase.verifyTrue(all(ismember(w.learnResult.Figures, created)));
end

function sheetVariables = sheetWorkspace(sheetSource)
    % Run a Learn sheet in this workspace and return every variable it leaves.
    run(sheetSource);
    sheetNames = setdiff(who, {'sheetSource'});
    sheetVariables = struct();
    for sheetIndex = 1:numel(sheetNames)
        sheetVariables.(sheetNames{sheetIndex}) = eval(sheetNames{sheetIndex});
    end
end

function source = sheetFile(name)
    root = fileparts(fileparts(mfilename('fullpath')));
    source = char(fullfile(root, 'examples', 'learn', name + ".m"));
end

function closeCreated(original)
    figures = findall(groot, 'Type', 'figure');
    for index = 1:numel(figures)
        if ~any(figures(index) == original)
            delete(figures(index));
        end
    end
end
