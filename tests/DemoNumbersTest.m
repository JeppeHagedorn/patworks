classdef DemoNumbersTest < matlab.unittest.TestCase
    %DemoNumbersTest - The numbers a few registered demos report
    %   DemoSmokeTest only checks that every demo runs and returns its
    %   result. This class runs a few fast, deterministic demos headless
    %   (Visible="off", no pauses, CreateFigures=false where a demo has it)
    %   and checks the numbers in RESULT.Metrics against values derived
    %   independently of PATworks: closed forms, counts read from the
    %   demo's design, or reference values computed in NumPy from the
    %   demo's (noise-free) data. Where a number depends on random noise
    %   that NumPy cannot regenerate (MATLAB's randn), a property with a
    %   stated statistical reason is checked instead.

    methods (TestClassSetup)
        function addPaths(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'examples')));
        end
    end

    methods (Test, TestTags = {'Demos'})
        function crossValidationDesignsMatchAnIndependentPLS(testCase)
            % The demo's data have no random part: 24 scans of 12
            % specimens (1 or 3 scans each), X = y*analyte band + matrix
            % band + a fixed ripple. The folds below follow from the
            % documented rules of makeSplits (class-wise venetian blinds
            % over whole specimens with specimen 1 locked to fold 3;
            % group-time windows 5 + gap 1 + 2 specimens). The RMSE values
            % were computed in NumPy with a mean-centred two-component
            % PLS1 (NIPALS, and checked against the equivalent Krylov
            % least-squares form, agreeing to 1e-15) on exactly these folds.
            % RelTol 1e-9 leaves room for rounding differences between PLS
            % algorithms only.
            result = demoCrossValidationDesigns(Visible="off", PauseBetweenSteps=false, ...
                CreateFigures=false);
            metrics = result.Metrics;
            testCase.verifyEmpty(result.Figures, "CreateFigures=false opens no figure.");
            testCase.verifyEqual(result.Specimen, repelem((1:12).', repmat([1; 3], 6, 1)), ...
                "The specimen of every scan, in reading order.");
            testCase.verifyEqual(metrics.PhysicalSpecimens, 12);
            testCase.verifyEqual(metrics.SharedGroups, 0, ...
                "No specimen may be in training and test of one fold.");

            % Blinds: A = specimens 1-4, B = 5-8, C = 9-12; venetian
            % within each material gives folds 1 2 3 1, and the lock moves
            % specimen 1 to fold 3.
            blindsTest = {[6:9, 14:17, 22:24].', [2:4, 10:12, 18:20].', [1; 5; 13; 21]};
            for fold = 1:3
                testCase.verifyEqual(sort(result.BlindsSplits(fold).TestIndices(:)), blindsTest{fold}, ...
                    sprintf("Blinds fold %d tests these scans.", fold));
            end
            testCase.verifyEqual(metrics.TestedRows, 24, "The blinds test every scan once.");
            testCase.verifyEqual(metrics.PooledRMSE, 0.012053027260354426, ...
                "Pooled RMSECV of the blinds (NumPy reference).", RelTol=1e-9);
            testCase.verifyEqual(metrics.MeanFoldRMSE, 0.012505762208828056, ...
                "Mean of the three fold RMSEs (NumPy reference).", RelTol=1e-9);
            testCase.verifyNotEqual(metrics.MeanFoldRMSE, metrics.PooledRMSE, ...
                "With folds of 11, 9 and 4 scans the mean-fold and pooled RMSE differ.");

            % Forward windows over specimens: train 1-5, 1-7, 1-9; skip
            % one specimen; test specimens 7-8, 9-10, 11-12 (scans 13-24).
            forwardTrain = {(1:9).', (1:13).', (1:17).'};
            forwardTest = {(13:16).', (17:20).', (21:24).'};
            for fold = 1:3
                testCase.verifyEqual(result.ForwardSplits(fold).TrainIndices(:), forwardTrain{fold}, ...
                    sprintf("Forward fold %d trains on the earlier specimens only.", fold));
                testCase.verifyEqual(result.ForwardSplits(fold).TestIndices(:), forwardTest{fold}, ...
                    sprintf("Forward fold %d tests the next two specimens.", fold));
            end
            testCase.verifyEqual(metrics.ForwardTestedRows, 12);
            testCase.verifyEqual(metrics.ForwardRMSE, 0.013588761259876368, ...
                "Pooled RMSE of the forward windows (NumPy reference).", RelTol=1e-9);
        end
    end

    methods (Test, TestTags = {'Graphics', 'Demos'})
        function experimentalDesignRecoversTheGeneratingSurface(testCase)
            % A 3 x 3 full factorial, replicated twice, plus two centre
            % runs: 20 runs. The quadratic model in two factors has six
            % terms (1, z1, z2, z1*z2, z1^2, z2^2), so 14 residual degrees
            % of freedom. The response is
            % 10 + 2 z1 - z2 + 1.5 z1 z2 - 2 z1^2 - 1.2 z2^2 + N(0, 0.12^2),
            % so the true mean is 10 at the centre (50 degC, pH 6), 7.3 at
            % (30 degC, pH 5) and 9.3 at (70 degC, pH 7). The standard
            % errors of the fitted mean on this design (sigma = 0.12) are
            % 0.051 at the centre and 0.076 at those corners (NumPy, from
            % (X'X)^-1), so tolerances of 0.3 and 0.4 are about five
            % standard errors. SSE/sigma^2 is chi-square with 14 degrees of
            % freedom, so RMSE = sqrt(SSE/20) lies in [0.044, 0.166] with
            % probability 0.999.
            testCase.closeNewFigures();
            result = demoExperimentalDesign(Visible="off", PauseBetweenSteps=false);
            metrics = result.Metrics;
            testCase.verifyEqual(metrics.RunCount, 20);
            testCase.verifyEqual(metrics.ModelRank, 6);
            testCase.verifyEqual(metrics.ResidualDF, 14);
            testCase.verifyGreaterThan(metrics.ResidualRMSE, 0.04);
            testCase.verifyLessThan(metrics.ResidualRMSE, 0.17);
            testCase.verifyGreaterThan(metrics.MeanIntervalWidth, 0);
            testCase.verifyEqual(result.Prediction(1), 7.3, ...
                "Fitted mean at 30 degC, pH 5 (first grid point).", AbsTol=0.4);
            testCase.verifyEqual(result.Prediction(end), 9.3, ...
                "Fitted mean at 70 degC, pH 7 (last grid point).", AbsTol=0.4);
            centre = result.Model.predict(table(50, 6, 'VariableNames', {'Temperature', 'pH'}));
            testCase.verifyEqual(centre, 10, "Fitted mean at the centre.", AbsTol=0.3);
        end

        function experimentWindowsFindAndConfirmTheSetting(testCase)
            % The suggestion for three factors is 10 terms + 7 = 17 runs, and
            % the demo asks for one more. The simulated process is
            % yield = 88 + 3t + 1.2p + 4m - 1.5tp - 2tm - 5.5t^2 - 4p^2 - 2.2m^2
            % and impurity = 1.15 + 0.6t + 0.2p + 0.4m + 0.3tm + 0.2t^2 + 0.2p^2
            % with scatter 0.6 and 0.07. Refitted in NumPy on the plan and the
            % random numbers of the demo, the best yield is 89.33 on the
            % impurity limit and 88.36 with the range of a new run inside. With
            % other near-optimal plans and the same random numbers they stay
            % within 0.5 of this. The fitted yield in the middle of the region is
            % about 88.4: a search that finds nothing better fails the first check.
            testCase.closeNewFigures();
            before = findall(groot, 'Type', 'figure');
            result = demoExperimentWindows(Visible="off", PauseBetweenSteps=false);
            metrics = result.Metrics;
            testCase.verifyEqual([metrics.SuggestedRuns, metrics.NumRuns], [17 18]);
            testCase.verifyEqual(metrics.YieldOnLimit, 89.33, AbsTol=0.6);
            testCase.verifyEqual(metrics.YieldRangeInside, 88.36, AbsTol=0.6);
            testCase.verifyLessThan(metrics.YieldRangeInside, metrics.YieldOnLimit);
            testCase.verifyLessThanOrEqual(metrics.ImpurityUpper, 1.3 + 1e-9);
            testCase.verifyTrue(metrics.ScriptsRebuildResult);
            testCase.verifyFalse(any(ismissing(result.Results), 'all'));
            % One round was asked for: there cannot be advice to stop yet.
            testCase.verifyEqual(result.Next.Status, "continue");
            testCase.verifyEqual(height(result.Next.Settings), 1);
            testCase.verifyEqual(result.Next.Stop.WorthwhileGain(1), 1);
            testCase.verifyTrue(metrics.ChanceNothingBetter >= 0 && metrics.ChanceNothingBetter <= 1);
            % Only the static plot is left: the demo closes its two windows.
            testCase.verifyEqual(setdiff(findall(groot, 'Type', 'figure'), before), result.Figures(:));
        end

        function nextRunsShowsAPlanAndRounds(testCase)
            % The yield 88 + 3t + 1.2p + 4m - 1.5tp - 2tm - 5.5t^2 - 4p^2 - 2.2m^2
            % is 89.95 at its highest (grid of 201 points per factor, NumPy). With the
            % scatter of the demo, 0.3, the setting of a plan of 17 runs loses at
            % most a few tenths, and the second-order model predicts left-out runs
            % with an R2 above 0.9 (200 plans, NumPy). For the coffee the brews
            % depend on MATLAB's random numbers, so only its record and its true
            % score are checked.
            testCase.closeNewFigures();
            result = demoNextRuns(Visible="off", PauseBetweenSteps=false);
            metrics = result.Metrics;
            testCase.verifyEqual(metrics.PlanRuns, 17);
            testCase.verifyEqual(metrics.YieldAtPlanBest, 89.95, AbsTol=0.5);
            testCase.verifyGreaterThan(metrics.PredictedR2, 0.9);
            testCase.verifyEqual(metrics.QuadraticServesYield, "yes");
            testCase.verifyEqual([metrics.CoffeeRuns, metrics.CoffeeRounds], [12 3]);
            testCase.verifyEqual(numel(unique(result.Plan.RunIDs)), 12);
            testCase.verifyFalse(any(isnan(result.Results.Taste)));
            coffee = demoSupport.tastingProcess();
            best = result.Next.Best.Setting;
            scores = coffee.Truth(table(92, best.Time, best.Grind, ...
                VariableNames=["Temperature", "Time", "Grind"]));
            testCase.verifyEqual(metrics.TasteAtBest, scores(1), AbsTol=1e-12);
            testCase.verifyNumElements(result.Figures, 1);
        end

        function scalingSeparatesColumnAndRowMethods(testCase)
            % Standard and Pareto scaling centre every calibration column,
            % so their column means are zero up to rounding; the four row
            % methods centre nothing. L2 normalisation gives every held-out
            % row unit length; min-max rows lie in [0, 1] and contain a 0
            % and a 1, so their L2 norm is between 1 and sqrt(512). On the
            % 512-point axis linspace(900, 1700, 512) the variable nearest
            % 1120 nm is number 142 (1120.74 nm), and 1080-1180 nm holds
            % variables 116-179 (1080.04-1178.67 nm).
            testCase.closeNewFigures();
            result = demoScaling(Visible="off", PauseBetweenSteps=false);
            metrics = result.Metrics;
            testCase.verifyEqual(metrics.Methods, ["Standard: columns","Pareto: columns","L2: rows", ...
                "Min-max: rows","Point 1120 nm","Band area 1080-1180 nm"]);
            testCase.verifyLessThan(metrics.CalibrationColumnMeanMagnitude(1:2), 1e-12);
            testCase.verifyGreaterThan(metrics.CalibrationColumnMeanMagnitude(3:6), 1e-4);
            testCase.verifyEqual(metrics.HeldOutMedianL2RowNorm(3), 1, AbsTol=1e-12);
            testCase.verifyGreaterThanOrEqual(metrics.HeldOutMedianL2RowNorm(4), 1 - 1e-12);
            testCase.verifyLessThanOrEqual(metrics.HeldOutMedianL2RowNorm(4), sqrt(512));
            testCase.verifyEqual(double(result.Fitted{5}.PointIndex), 142);
            testCase.verifyEqual(reshape(double(result.Fitted{6}.Indices), 1, []), 116:179);
        end

        function resamplingAndMetadataRoundTrip(testCase)
            % 512 measured channels resampled to 257; scaling by 1.1,
            % adding 0.1, subtracting 0.1 and dividing by 1.1 restores
            % spectra of magnitude below 2 to within a few eps.
            testCase.closeNewFigures();
            result = demoResamplingMetadata(Visible="off", PauseBetweenSteps=false);
            metrics = result.Metrics;
            testCase.verifyEqual(metrics.InputVariables, 512);
            testCase.verifyEqual(metrics.OutputVariables, 257);
            testCase.verifyGreaterThanOrEqual(metrics.MetadataRoundTripMaxError, 0);
            testCase.verifyLessThan(metrics.MetadataRoundTripMaxError, 1e-12);
        end

        function intensityConversionsRoundTrip(testCase)
            % The three pairs and their inverses are closed forms
            % (T = 10^-A, F = (1-R)^2/(2R), A = log10(1/R)) on positive
            % inputs with R in (0.2, 0.8): the round trip is exact up to
            % rounding, far below 1e-12.
            testCase.closeNewFigures();
            result = demoIntensityUnits(Visible="off", PauseBetweenSteps=false);
            metrics = result.Metrics;
            testCase.verifyEqual(metrics.OutputUnits, ["transmittance","kubelka_munk","pseudoabsorbance"]);
            testCase.verifySize(metrics.MaxRoundTripErrors, [1 3]);
            testCase.verifyGreaterThanOrEqual(metrics.MaxRoundTripErrors, 0);
            testCase.verifyLessThan(metrics.MaxRoundTripErrors, 1e-12);
        end
    end

    methods (Access = private)
        function closeNewFigures(testCase)
            % Close the figures a demo opens when the test ends.
            before = findall(groot, 'Type', 'figure');
            testCase.addTeardown(@() delete(setdiff(findall(groot, 'Type', 'figure'), before)));
        end
    end
end
