classdef RowWiseStepsTest < matlab.unittest.TestCase
    %RowWiseStepsTest - Guard of the steps that screens apply once instead of once per fold
    %   describeScreeningStep names the preprocessing steps that screenPLS,
    %   plsPathSearch and the batched PLS1 engines apply once to all rows. A
    %   step that learned something from other rows would let held-out
    %   spectra into the training rows there, so every named class is
    %   checked here: exactly for that, and to rounding for "a spectrum on
    %   its own gives the row it gives in a batch".

    methods (TestClassSetup)
        function addRoot(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function aFitOnOtherRowsChangesNothing(testCase)
            % The same single spectrum goes through the step fitted on two
            % disjoint sets of rows. The input is the same, so any
            % difference comes from what the fit learned: a leak.
            X = spectra(12);
            steps = [listedSteps(), otherSettings()];
            for k = 1:numel(steps)
                testCase.verifyEqual(largestFitEffect(steps{k}, X), 0, ...
                    class(steps{k}) + " (step " + k + ") depends on the rows it was fitted on.");
            end
        end

        function theGuardDetectsAStepThatLearns(testCase)
            X = spectra(12);
            testCase.verifyGreaterThan(largestFitEffect(patworks.preprocessing.MSC(), X), 1e-6);
            testCase.verifyGreaterThan(largestFitEffect(patworks.preprocessing.MeanCenter(), X), 1e-6);
        end

        function aRowAloneEqualsItsRowInTheBatch(testCase)
            % A matter of rounding, not of leakage. Baseline steps return
            % values at rounding level at their anchors, hence AbsTol.
            X = spectra(12);
            steps = [listedSteps(), otherSettings()];
            for k = 1:numel(steps)
                fitted = fit(steps{k}, X);
                batch = transform(fitted, X);
                alone = zeros(size(batch));
                for row = 1:size(X, 1)
                    alone(row, :) = transform(fitted, X(row, :));
                end
                testCase.verifyTrue(all(isfinite(batch), 'all'), class(steps{k}));
                testCase.verifyEqual(alone, batch, ...
                    class(steps{k}) + " (step " + k + ") differs between a row and a batch.", ...
                    RelTol=1e-12, AbsTol=1e-12 * max(abs(X), [], 'all'));
            end
        end

        function everyListedClassIsTested(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            source = fileread(fullfile(root, '+patworks', '+modelSelection', '+internal', ...
                'describeScreeningStep.m'));
            tokens = regexp(source, '"patworks\.preprocessing\.(\w+)"', 'tokens');
            named = unique("patworks.preprocessing." + string([tokens{:}]));
            steps = listedSteps();
            tested = unique(string(cellfun(@class, steps, UniformOutput=false)));
            testCase.verifyEqual(reshape(tested, 1, []), reshape(named, 1, []), ...
                "listedSteps() must hold one step of every class named in describeScreeningStep.");
            testCase.verifyNumElements(steps, numel(tested));
            steps = [steps, otherSettings()];
            for k = 1:numel(steps)
                testCase.verifyTrue(isHoisted(steps{k}), class(steps{k}));
            end
        end

        function learnedSettingsStayPerFold(testCase)
            steps = {patworks.preprocessing.WhittakerFilter(Lambda="gcv"), ...
                patworks.preprocessing.WhittakerFilter(Lambda="cv", LambdaScope="calibration"), ...
                patworks.preprocessing.PSplineSmoother(Lambda="gcv"), ...
                patworks.preprocessing.PSplineSmoother(Lambda="cv", LambdaScope="calibration"), ...
                patworks.preprocessing.PSplineSmoother(Lambda=0), ...
                patworks.preprocessing.EISC(), ...
                patworks.preprocessing.MSC(), ...
                patworks.preprocessing.EMSC(), ...
                patworks.preprocessing.PQN(), ...
                patworks.preprocessing.SavGol(Dimension=1), ...
                patworks.preprocessing.ModifiedSincFilter(Dimension=1)};
            for k = 1:numel(steps)
                testCase.verifyFalse(isHoisted(steps{k}), class(steps{k}) + " (step " + k + ")");
            end
            % One such step keeps its whole Pipeline inside the folds.
            fixed = patworks.preprocessing.WhittakerFilter(Lambda=100);
            testCase.verifyTrue(isHoisted(patworks.Pipeline({fixed, patworks.preprocessing.SNV()})));
            testCase.verifyFalse(isHoisted(patworks.Pipeline({fixed, steps{1}})));
        end

        function hoistedScreenEqualsPerFoldCrossValidation(testCase)
            % Behind every step: nothing, a row-wise step and a step that
            % is fitted per fold, so each node of the screen is a leaf and
            % has both kinds of children. crossValidate fits every step
            % inside every fold.
            [X, y] = spectra(24);
            splits = patworks.modelSelection.makeSplits(24, Method="venetian", NumFolds=3);
            steps = addedSteps();
            stages = {steps, {[], patworks.preprocessing.SNV(), patworks.preprocessing.MeanCenter()}};
            result = patworks.modelSelection.screenPLS(stages, 1:2, X, y, Splits=splits, ...
                Refit=false, NJobs=1);
            testCase.verifyEqual(result.NumPipelines, 3 * numel(steps));
            testCase.verifyTrue(all(result.Models.Status == "passed"));
            for id = reshape(find(result.Models.NumComponents == 2), 1, [])
                pipe = patworks.modelSelection.reconstructScreenedPipeline(result, id);
                cv = patworks.modelSelection.crossValidate(pipe, X, y, Splits=splits, ...
                    Scoring="rmse", Aggregation="pooled", NJobs=1);
                testCase.verifyEqual(result.Models.RMSECV(id), cv.PooledScore, ...
                    result.Models.Recipe(id), RelTol=1e-10, AbsTol=1e-12);
            end
        end

        function batchedPathAcceptsTheSteps(testCase)
            [X, y] = spectra(24);
            model = patworks.regression.PLS(NumComponents=2);
            steps = addedSteps();
            for k = 1:numel(steps)
                plan = patworks.regression.internal.fastPLS1Template( ...
                    patworks.Pipeline({steps{k}, model}), X, y);
                testCase.verifyTrue(plan.Eligible, class(steps{k}));
            end
            plan = patworks.regression.internal.fastPLS1Template(patworks.Pipeline( ...
                {patworks.preprocessing.WhittakerFilter(Lambda="gcv"), model}), X, y);
            testCase.verifyFalse(plan.Eligible);

            folds = mod((0:23).', 4) + 1;
            recipes = struct('Name', {"whittaker", "pspline", "tophat"});
            search = @() patworks.modelSelection.plsPathSearch(@recipe, recipes, 1:3, X, y, ...
                FoldIDs=folds, Refit=false, NJobs=1);
            fast = search();
            scope = patworks.internal.fastPLS1("off"); %#ok<NASGU>
            exact = search();
            clear scope
            testCase.verifyEqual(fast.Execution.Reason, "batched-pls1");
            testCase.verifyEqual(fast.Results.SelectionScore, exact.Results.SelectionScore, RelTol=1e-8);
            testCase.verifyEqual(fast.BestIndex, exact.BestIndex);
            % Three recipes: once each, and once per fold.
            testCase.verifyEqual(fast.Work.PreprocessingFitCalls, 3);
            testCase.verifyEqual(exact.Work.PreprocessingFitCalls, 12);
        end
    end
end

function [X, y] = spectra(n)
    % N strictly positive spectra of 128 channels (0.19 to 1.23): three bands
    % of varying height on a sloping baseline with a small fast ripple (work
    % for the smoothers). y follows two band heights and a part X lacks.
    channel = 1:128;
    row = (1:n).';
    band = @(centre, width) exp(-((channel - centre) / width).^2);
    first = 0.5 + 0.3 * sin(1.7 * row);
    second = 0.4 + 0.25 * cos(2.3 * row);
    third = 0.3 + 0.2 * sin(0.9 * row + 1);
    baseline = 0.3 + 0.1 * cos(0.6 * row) + (0.1 + 0.08 * sin(1.1 * row)) .* (channel - 1) / 127;
    ripple = 0.01 * sin(2.6 * channel + 0.01 * row .* channel);
    X = first .* band(35, 6) + second .* band(70, 9) + third .* band(100, 5) + baseline + ripple;
    y = 2 * first + 0.5 * second + 0.1 * sin(5 * row);
end

function curve = background()
    % A fixed "measured" background: one broad band on an offset.
    curve = 0.2 + 0.5 * exp(-(((1:128) - 90) / 40).^2);
end

function steps = listedSteps()
    % One step of every class describeScreeningStep names, with settings
    % that suit 128 channels. NJobs=1: no pool for twelve rows.
    steps = [{ ...
        patworks.preprocessing.SavGol(Window=7, PolyOrder=2, Derivative=1), ...
        patworks.preprocessing.MeanFilter(), ...
        patworks.preprocessing.MedianFilter(NJobs=1), ...
        patworks.preprocessing.HampelFilter(), ...
        patworks.preprocessing.ModifiedSincFilter(Window=9), ...
        patworks.preprocessing.NorrisWilliamsDerivative(), ...
        patworks.preprocessing.SIMCADerivative(), ...
        patworks.preprocessing.SNV(), ...
        patworks.preprocessing.RNV(NJobs=1), ...
        patworks.preprocessing.SubsetSNV(Variables=5:30), ...
        patworks.preprocessing.VectorNormalizer(), ...
        patworks.preprocessing.RangeNormalizer(), ...
        patworks.preprocessing.BandNormalizer(Start=10, End=20, PositionUnits="index"), ...
        patworks.preprocessing.PeakNormalizer(Point=15, PositionUnits="index"), ...
        patworks.preprocessing.CenteredVectorNormalizer(), ...
        patworks.preprocessing.AirPLS(NJobs=1), ...
        patworks.preprocessing.ArPLS(NJobs=1), ...
        patworks.preprocessing.AsLS(NJobs=1), ...
        patworks.preprocessing.ConstantBaseline(Start=1, End=5, PositionUnits="index"), ...
        patworks.preprocessing.SplineBaseline(Indices=[1 30 64 100 128]), ...
        patworks.preprocessing.LinearBaseline(), ...
        patworks.preprocessing.PolynomialBaseline(Order=2), ...
        patworks.preprocessing.RubberbandBaseline(NJobs=1), ...
        patworks.preprocessing.NonNegativeClip(), ...
        patworks.preprocessing.IntensityConverter(), ...
        patworks.preprocessing.RangeSelector(Start=5, End=40, PositionUnits="index"), ...
        patworks.preprocessing.IndexSelector(Features=1:2:128)}, ...
        addedSteps()];
end

function steps = addedSteps()
    % The eleven classes added to the list after 1.2.0.
    steps = { ...
        patworks.preprocessing.BEADS(MaxIterations=10), ...
        patworks.preprocessing.IModPolyBaseline(Order=3), ...
        patworks.preprocessing.LOWESSSmoother(Span=0.2, RobustIterations=2), ...
        patworks.preprocessing.GaussianSmoother(Sigma=2), ...
        patworks.preprocessing.BackgroundFit(Background=background()), ...
        patworks.preprocessing.SNIPBaseline(MaxHalfWidth=8), ...
        patworks.preprocessing.TopHatBaseline(HalfWidth=8), ...
        patworks.preprocessing.WaveletDenoiser(), ...
        patworks.preprocessing.ReferenceBaseline(Reference=background(), ScaleReference=true, ...
            Start=5, End=20, PositionUnits="index"), ...
        patworks.preprocessing.WhittakerFilter(Lambda=100), ...
        patworks.preprocessing.PSplineSmoother(Lambda=10, NumKnots=20)};
end

function steps = otherSettings()
    % Option values that take another branch of the same classes.
    weights = ones(1, 128);
    weights(60:64) = 0;
    steps = { ...
        patworks.preprocessing.SavGol(Window=9, PolyOrder=2, PaddingMode="interp"), ...
        patworks.preprocessing.NorrisWilliamsDerivative(Derivative=2, PaddingMode="mirror"), ...
        patworks.preprocessing.VectorNormalizer(LNorm=1), ...
        patworks.preprocessing.RangeNormalizer(UseMin=false), ...
        patworks.preprocessing.BandNormalizer(Start=25, End=46, PositionUnits="index", ...
            Axis=linspace(1100, 1700, 128), Aggregation="area", BaselineCorrection=true), ...
        patworks.preprocessing.AsLS(Solver="sparse", NJobs=1), ...
        patworks.preprocessing.BEADS(Solver="pcg", Lambdas=[0.04 0.4 0.32], MaxIterations=10), ...
        patworks.preprocessing.BEADS(FilterOrder=2, Lambdas=[0.04 0.4 0.32], ...
            Output="denoised", MaxIterations=10), ...
        patworks.preprocessing.LOWESSSmoother(), ...
        patworks.preprocessing.BackgroundFit(Background=background(), Baseline="whittaker", Lambda=1e4), ...
        patworks.preprocessing.BackgroundFit(Background=background(), Baseline="none", ...
            NonNegativeScale=false), ...
        patworks.preprocessing.SNIPBaseline(MaxHalfWidth=8, Transform="lls", Decreasing=true), ...
        patworks.preprocessing.TopHatBaseline(HalfWidth=8, SmoothBaseline=true), ...
        patworks.preprocessing.WaveletDenoiser(Wavelet="db4", Level=3, Threshold="visu", ...
            ThresholdRule="hard", Extension="periodic", NoiseEstimate="level"), ...
        patworks.preprocessing.ReferenceBaseline(Reference=background()), ...
        patworks.preprocessing.WhittakerFilter(Lambda=100, Solver="sparse", Weights=weights, NJobs=1), ...
        patworks.preprocessing.PSplineSmoother(Lambda=10, NumKnots=20, Degree=2, Order=1)};
end

function effect = largestFitEffect(step, X)
    % Largest change of a transformed spectrum when the step is fitted on
    % the second half of the rows instead of the first (NaN counts as Inf).
    half = size(X, 1) / 2;
    one = fit(step, X(1:half, :));
    two = fit(step, X(half + 1:end, :));
    effect = 0;
    for row = 1:size(X, 1)
        a = transform(one, X(row, :));
        b = transform(two, X(row, :));
        if ~isequal(a, b)
            change = abs(a - b);
            change(isnan(change)) = Inf;
            effect = max([effect, change]);
        end
    end
end

function tf = isHoisted(step)
    [~, ~, tf] = patworks.modelSelection.internal.describeScreeningStep(step);
end

function prefix = recipe(settings)
    switch settings.Name
        case "whittaker"
            prefix = patworks.preprocessing.WhittakerFilter(Lambda=100);
        case "pspline"
            prefix = patworks.preprocessing.PSplineSmoother(Lambda=10, NumKnots=20);
        otherwise
            prefix = patworks.preprocessing.TopHatBaseline(HalfWidth=8);
    end
end
