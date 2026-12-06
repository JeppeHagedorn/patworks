classdef CoreReviewFixesTest < matlab.unittest.TestCase
    %CoreReviewFixesTest - Regression tests for the core review findings
    %   C1/M1 SpectralData in cross-validation (axis per fold, per-row
    %   metadata sliced), C2 PACLS residual shapes, C3 PLS intercept, M2
    %   responses on predict paths, M3 fixed-library CLS in a pipeline, M4
    %   feature guards from an explicit axis only, M7 Direction conflicts,
    %   M9 external group labels, NoAxis for axis-like positions on matrices,
    %   and the nested outer metric.

    methods (TestClassSetup)
        function addRepository(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end

    methods (Test)
        % ------------------------------------------------------------ C1
        function crossValidateOnSpectralDataUsesTheAxis(testCase)
            d = spectralExample();
            splits = patworks.modelSelection.makeSplits(d.NumSamples, NumFolds=4);
            pipe = patworks.Pipeline({ ...
                patworks.preprocessing.RangeSelector(Start=420, End=500), ...
                patworks.regression.PLS(NumComponents=2)});
            explicit = patworks.Pipeline({ ...
                patworks.preprocessing.RangeSelector(Start=420, End=500, ...
                    PositionUnits="axis", XAxis=d.Axis), ...
                patworks.regression.PLS(NumComponents=2)});

            cv = patworks.modelSelection.crossValidate(pipe, d, Splits=splits, ...
                ReturnModels=true, NJobs=1);
            reference = patworks.modelSelection.crossValidate(explicit, d.X, d.Y, ...
                Splits=splits, NJobs=1);

            testCase.verifyEqual(cv.Score, reference.Score, AbsTol=1e-12);
            testCase.verifyEqual(cv.OutOfFoldPredictions, ...
                reference.OutOfFoldPredictions, AbsTol=1e-12);
            model = fit(pipe, d);
            kept = getSupport(model.Steps{1}, Indices=true);
            testCase.verifyEqual(kept, find(d.Axis >= 420 & d.Axis <= 500));
            for fold = 1:numel(cv.FittedModels)
                testCase.verifyEqual(getSupport(cv.FittedModels{fold}.Steps{1}, ...
                    Indices=true), kept);
            end
        end

        function searchesAcceptSpectralData(testCase)
            d = spectralExample();
            splits = patworks.modelSelection.makeSplits(d.NumSamples, NumFolds=4);
            prefix = @(~) patworks.preprocessing.RangeSelector(Start=420, End=500);
            path = patworks.modelSelection.plsPathSearch(prefix, struct(), 1:3, d, ...
                Splits=splits, NJobs=1);
            factory = @(p) patworks.Pipeline({prefix(p), ...
                patworks.regression.PLS(NumComponents=p.NumComponents)});
            grid = patworks.modelSelection.gridSearch(factory, ...
                struct('NumComponents', {1, 2, 3}), d, Splits=splits, NJobs=1);
            kept = find(d.Axis >= 420 & d.Axis <= 500);
            testCase.verifyEqual(getSupport(grid.BestEstimator.Steps{1}, Indices=true), kept);
            testCase.verifyEqual(getSupport(path.BestEstimator.Steps{1}, Indices=true), kept);
            testCase.verifyEqual(string(grid.Scoring), "rmse");
        end

        function axisPositionsWithoutAnAxisRaiseNoAxis(testCase)
            d = spectralExample();
            step = patworks.preprocessing.RangeSelector(Start=420, End=500);
            testCase.verifyError(@() fit(step, d.X), 'patworks:preprocessing:NoAxis');
            testCase.verifyError(@() fit(patworks.preprocessing.PeakNormalizer(Point=450), d.X), ...
                'patworks:preprocessing:NoAxis');
            clipped = fit(patworks.preprocessing.RangeSelector(Start=3, End=999, ...
                PositionUnits="index"), d.X);
            testCase.verifyEqual(getSupport(clipped, Indices=true), 3:d.NumVariables);
        end

        % ------------------------------------------------------------ M1
        function epoInAPipelineCrossValidatesOnSpectralData(testCase)
            d = spectralExample();
            splits = patworks.modelSelection.makeSplits(d.NumSamples, NumFolds=4);
            external = d.X(1:5, :) + 0.01*(1:5).'*ones(1, d.NumVariables);
            pipe = patworks.Pipeline({patworks.preprocessing.EPO(NumComponents=1), ...
                patworks.regression.PLS(NumComponents=2)});
            meta = struct('XExternal', external);

            cv = patworks.modelSelection.crossValidate(pipe, d, Splits=splits, ...
                Metadata=meta, NJobs=1);
            full = d.metadata();
            full.XExternal = external;
            viaMetadata = patworks.modelSelection.crossValidate(pipe, d.X, d.Y, ...
                Splits=splits, Metadata=full, NJobs=1);

            testCase.verifyTrue(isfinite(cv.Score));
            testCase.verifyEqual(viaMetadata.Score, cv.Score, AbsTol=1e-12);
        end

        function perRowMetadataIsSlicedPerFold(testCase)
            d = spectralExample();
            [~, ~, meta, sample] = patworks.modelSelection.internal.splitRowMetadata( ...
                d, [], struct('Lot', (1:d.NumSamples).', 'Reference', [1 2 3]));
            testCase.verifyTrue(isfield(sample, 'SampleIDs'));
            testCase.verifyTrue(isfield(sample, 'Lot'));
            testCase.verifyFalse(isfield(meta, 'SampleIDs'));
            testCase.verifyEqual(meta.Reference, [1 2 3]);
            testCase.verifyEqual(meta.XAxis, d.Axis);
        end

        % ------------------------------------------------------------ M9
        function externalLabelsNeverComeFromFittedRows(testCase)
            X = spectralExample().X;
            external = X(1:6, :) + [0; 0.1; 0; 0.2; 0; 0.3]*ones(1, size(X, 2));
            ids = patworks.preprocessing.internal.externalGroupIDs( ...
                struct('SampleIDs', ["a"; "a"; "b"; "b"; "c"; "c"]), 6, 6);
            testCase.verifyEmpty(ids);
            ids = patworks.preprocessing.internal.externalGroupIDs( ...
                struct('SampleIDs', ["a"; "a"; "b"; "b"; "c"; "c"]), 6, 20);
            testCase.verifyEqual(ids, ["a"; "a"; "b"; "b"; "c"; "c"]);

            singleton = struct('XExternal', external, 'ExternalSampleIDs', (1:6).');
            fitted = testCase.verifyWarning(@() fit(patworks.preprocessing.EPO(), X, ...
                [], Metadata=singleton), 'patworks:preprocessing:SingletonGroups');
            testCase.verifySize(fitted.VExternal, [size(X, 2) 0]);
        end

        % ------------------------------------------------------------ M2
        function diagnosticsIgnoreUnusableStoredResponses(testCase)
            d = spectralExample();
            two = patworks.SpectralData(d.X, Axis=d.Axis, Y=[d.Y, 2*d.Y + 1]);
            model = fit(patworks.regression.PLS(NumComponents=2), d.X, d.Y);
            data = diagnostics(model, two);
            testCase.verifyEmpty(data.Metrics);
            unassayed = patworks.SpectralData(d.X, Axis=d.Axis, Y=NaN(d.NumSamples, 1));
            data = diagnostics(model, unassayed);
            testCase.verifyEmpty(data.Residuals);
            testCase.verifyError(@() score(model, unassayed), 'patworks:estimator:MissingResponses');
            data = diagnostics(model, d);
            testCase.verifyNotEmpty(data.Metrics);
        end

        function paclsPredictUnwrapsBeforeDiagnostics(testCase)
            [K, X, C] = mixtureExample();
            d = patworks.SpectralData(X, Y=C(:, 1));   % one response, two components
            model = fit(patworks.regression.PACLS(PureSpectra=K), X);
            testCase.verifyEqual(predict(model, d), C, AbsTol=1e-10);
        end

        % ------------------------------------------------------------ M3
        function fixedLibraryCLSInAPipelineIgnoresResponses(testCase)
            [K, X, C] = mixtureExample();
            d = patworks.SpectralData(X, Y=C);
            keepAll = patworks.preprocessing.RangeSelector();   % no-op first step
            pipe = fit(patworks.Pipeline({keepAll, ...
                patworks.regression.CLS(Algorithm="ls", PureSpectra=K)}), d);
            testCase.verifyEqual(predict(pipe, X), C, AbsTol=1e-10);
            paclsPipe = fit(patworks.Pipeline({keepAll, ...
                patworks.regression.PACLS(PureSpectra=K)}), d);
            testCase.verifyEqual(predict(paclsPipe, X), C, AbsTol=1e-10);
            testCase.verifyError(@() fit(patworks.regression.CLS(PureSpectra=K), X, C), ...
                'patworks:regression:ConflictingCalibration');
        end

        % ------------------------------------------------------------ M4
        function featureGuardOnlyFromAnExplicitAxis(testCase)
            K = mixtureExample();
            fractions = [0.3 0.7; 0.6 0.4; 0.5 0.5];
            blends = fractions*K;
            axis = linspace(1000, 1600, size(K, 2));
            model = fit(patworks.regression.CLS(Algorithm="iot", PureSpectra=K), ...
                patworks.SpectralData(blends, Axis=axis));
            testCase.verifyEmpty(model.FeatureSchema);
            testCase.verifyEqual(predict(model, blends), fractions, AbsTol=1e-8);
            guarded = fit(patworks.regression.CLS(Algorithm="iot", PureSpectra=K), ...
                blends, Metadata=struct('XAxis', axis));
            testCase.verifyNotEmpty(guarded.FeatureSchema);
        end

        % ------------------------------------------------------------ C2
        function residualShapesWithoutConcentrationsWarn(testCase)
            [K, X] = mixtureExample();
            calibration = [X; X(1, :) + 0.05*K(1, :).*linspace(0, 1, size(K, 2))];
            template = patworks.regression.PACLS(PureSpectra=K, NumResidualComponents=1);
            augmented = testCase.verifyWarning(@() fit(template, calibration), ...
                'patworks:regression:ResidualShapesNoEffect');
            plain = fit(patworks.regression.PACLS(PureSpectra=K), calibration);
            testCase.verifyEqual(predict(augmented, calibration), ...
                predict(plain, calibration), AbsTol=1e-10);
        end

        % ------------------------------------------------------------ C3
        function plsInterceptIsTheTrueIntercept(testCase)
            d = spectralExample();
            for scale = [false true]
                model = fit(patworks.regression.PLS(NumComponents=3, Scale=scale), d.X, d.Y);
                testCase.verifyEqual(model.Intercept, ...
                    model.YMean - model.XMean*model.Coef.', AbsTol=1e-10);
                testCase.verifyEqual(predict(model, d.X), ...
                    d.X*model.Coef.' + model.Intercept, AbsTol=1e-9);
            end
            huber = fit(patworks.regression.HuberPLS(NumComponents=2), d.X, d.Y);
            testCase.verifyEqual(predict(huber, d.X), ...
                d.X*huber.Coef.' + huber.Intercept, AbsTol=1e-9);
        end

        % ------------------------------------------------------------ M7
        function directionMustAgreeWithTheAutoMetric(testCase)
            d = spectralExample();
            splits = patworks.modelSelection.makeSplits(d.NumSamples, NumFolds=4);
            factory = @(p) patworks.regression.PLS(NumComponents=p.NumComponents);
            testCase.verifyError(@() patworks.modelSelection.gridSearch(factory, ...
                struct('NumComponents', {1, 2}), d, Splits=splits, ...
                Direction="maximize", NJobs=1), 'patworks:modelSelection:DirectionConflict');
            ok = patworks.modelSelection.gridSearch(factory, ...
                struct('NumComponents', {1, 2}), d, Splits=splits, ...
                Direction="minimize", NJobs=1);
            testCase.verifyEqual(string(ok.Direction), "minimize");

            folds = mod((0:d.NumSamples-1).', 4) + 1;
            workflow = @(X, y) patworks.modelSelection.crossValidate( ...
                patworks.regression.PLS(NumComponents=2), X, y, FoldIDs=folds, NJobs=1);
            testCase.verifyError(@() patworks.modelSelection.permutationTest(workflow, d, ...
                NumPermutations=3, Direction="maximize", NJobs=1), ...
                'patworks:modelSelection:DirectionConflict');
            result = patworks.modelSelection.permutationTest(workflow, d, ...
                NumPermutations=3, NJobs=1);
            testCase.verifyEqual(string(result.Direction), "minimize");
        end

        % ----------------------------------------------- nested outer metric
        function nestedOuterScoreFollowsTheInnerMetric(testCase)
            d = spectralExample();
            outer = patworks.modelSelection.makeSplits(d.NumSamples, NumFolds=3);
            search = @(X, y, inner, ~) patworks.modelSelection.gridSearch( ...
                @(p) patworks.regression.PLS(NumComponents=p.NumComponents), ...
                struct('NumComponents', {1, 2}), X, y, Splits=inner, ...
                Scoring="mae", NJobs=1);
            nested = patworks.modelSelection.nestedValidate(search, d, ...
                Splits=outer, NJobs=1);
            testCase.verifyEqual(string(nested.Scoring), "mae");
            testCase.verifyEqual(nested.PooledScore, ...
                mean(abs(nested.PooledTruth - nested.PooledPredictions)), AbsTol=1e-12);
        end
    end
end

function d = spectralExample()
    % 24 spectra on a 400:2:558 nm axis (80 variables) from two smooth
    % components; the response is the first component's amount.
    n = 24;
    axis = 400:2:558;
    a = 1 + 0.5*sin((1:n).'/2);
    b = 1 + 0.4*cos((1:n).'/3);
    g1 = exp(-((axis - 450)/20).^2);
    g2 = exp(-((axis - 520)/25).^2);
    wobble = 0.01*sin((1:n).'*(1:numel(axis))/7);
    X = a*g1 + b*g2 + wobble;
    d = patworks.SpectralData(X, Axis=axis, AxisName="Wavelength", ...
        AxisUnits="nm", Y=a);
end

function [K, X, C] = mixtureExample()
    x = linspace(1000, 1600, 121);
    K = [exp(-((x-1150)/60).^2); exp(-((x-1400)/80).^2)];
    C = [0.3 0.7; 0.6 0.4; 0.5 0.5; 0.2 0.9];
    X = C*K;
end
