classdef AdaptationTest < matlab.unittest.TestCase
    %AdaptationTest - Verify transfer maps, interpolation, and metadata calls

    properties (TestParameter)
        transferKind = struct('direct', "ds", 'piecewise', "pds", 'spectralSpace', "sst");
        pdsCase = struct( ...
            'denseScaled', struct('storage', "dense", 'scale', true), ...
            'denseUnscaled', struct('storage', "dense", 'scale', false), ...
            'bandScaled', struct('storage', "band", 'scale', true), ...
            'bandUnscaled', struct('storage', "band", 'scale', false));
        interpolationCase = struct( ...
            'linear', struct('method', "linear", 'expected', [1 2.5 4 6.5 9]), ...
            'cubic', struct('method', "cubic", 'expected', [1 2.25 4 6.25 9]), ...
            'pchip', struct('method', "pchip", 'expected', [1 2.28125 4 6.21875 9]));
        helperCase = struct( ...
            'subtract', struct('func', "subtractReference", 'key', "reference", ...
                'value', [0.5; 1], 'expected', [0.5 1.5 2.5; 3 4 5]), ...
            'divide', struct('func', "divideByReference", 'key', "reference", ...
                'value', [1 2 3], 'expected', [1 1 1; 4 2.5 2]), ...
            'scale', struct('func', "scaleByFactor", 'key', "factor", ...
                'value', [2; 3], 'expected', [2 4 6; 12 15 18]), ...
            'offset', struct('func', "addOffset", 'key', "offset", ...
                'value', 2, 'expected', [3 4 5; 6 7 8]));
    end

    methods (Test)
        function absentSourceEmitsIdentityWarning(testCase, transferKind)
            template = makeTransfer(transferKind);

            testCase.verifyWarning(@() template.fit([1 2; 3 4]), ...
                'patworks:adaptation:MissingSource');
        end

        function pairedSpectraAsResponsesAreRejected(testCase, transferKind)
            % fit(step, primary, secondary) used to warn and return an
            % identity step, so a transfer "ran" and changed nothing.
            template = makeTransfer(transferKind);
            primary = [1 2 3; 4 5 7; 2 1 0; 3 3 5];
            secondary = primary + 0.1;
            testCase.verifyError(@() template.fit(secondary, primary), ...
                'patworks:adaptation:SourceAsResponse');
            testCase.verifyError(@() template.fit(patworks.SpectralData(secondary), ...
                patworks.SpectralData(primary)), 'patworks:adaptation:SourceAsResponse');
            % Ordinary responses (one column) keep the documented identity warning.
            testCase.verifyWarning(@() template.fit(secondary, [1; 2; 3; 4]), ...
                'patworks:adaptation:MissingSource');
        end

        function absentSourceReturnsInput(testCase, transferKind)
            testCase.applyFixture(matlab.unittest.fixtures.SuppressedWarningsFixture( ...
                'patworks:adaptation:MissingSource'));
            template = makeTransfer(transferKind);
            fitted = template.fit([1 2; 3 4]);

            actual = fitted.transform([5 6]);

            testCase.verifyEqual(actual, [5 6], AbsTol=1e-12);
            testCase.verifyFalse(fitted.SourceProvided);
        end

        function sourceStandardsMustBePaired(testCase, transferKind)
            template = makeTransfer(transferKind);
            metadata = struct('XSource', ones(4, 3));

            testCase.verifyError(@() template.fit(ones(3, 3), Metadata=metadata), ...
                'patworks:adaptation:SourceSize');
        end

        function directStandardizationLearnsGlobalMap(testCase)
            mapping = [2 0.1 0; 0 3 0.2; 0.3 0 4];
            template = patworks.adaptation.DirectStandardization();

            fitted = template.fit(eye(3), Metadata=struct('XSource', mapping));
            actual = fitted.transform([1 2 3]);

            testCase.verifyEqual(actual, [1 2 3]*mapping, AbsTol=1e-12);
            testCase.verifySize(fitted.V, [3 3]);
        end

        function directStandardizationHandlesRankDeficiency(testCase)
            X = [1 2; 2 4; 3 6];
            template = patworks.adaptation.DirectStandardization();

            fitted = template.fit(X, Metadata=struct('XSource', 2*X));
            actual = fitted.transform([4 8]);

            testCase.verifyEqual(actual, [8 16], AbsTol=1e-11);
        end

        function directZeroRankMapRemainsZero(testCase)
            template = patworks.adaptation.DirectStandardization();

            fitted = template.fit(zeros(3, 2), Metadata=struct('XSource', ones(3, 2)));
            actual = fitted.transform([1 2]);

            testCase.verifyEqual(actual, [0 0], AbsTol=1e-12);
        end

        function piecewiseMapsIncludeLocalCenteringAndScaling(testCase, pdsCase)
            [X, source, Xtest, expected] = affineStandards();
            template = patworks.adaptation.PiecewiseDirectStandardization( ...
                WindowLength=1, NumComponents=1, ...
                Storage=pdsCase.storage, Scale=pdsCase.scale);

            fitted = template.fit(X, Metadata=struct('XSource', source));
            actual = fitted.transform(Xtest);

            testCase.verifyEqual(actual, expected, AbsTol=1e-10);
        end

        function bandStoragePreservesOversizedHalfWindow(testCase)
            [X, source, Xtest, expected] = affineStandards();
            template = patworks.adaptation.PiecewiseDirectStandardization( ...
                NumComponents=1, Storage="band");

            fitted = template.fit(X, Metadata=struct('XSource', source));
            actual = fitted.transform(Xtest);

            testCase.verifySize(fitted.CoefBand, [5 51]);
            testCase.verifyEmpty(fitted.T);
            testCase.verifyEqual(fitted.InteriorStart, 6);
            testCase.verifyEqual(fitted.InteriorEnd, 6);
            testCase.verifyEqual(actual, expected, AbsTol=1e-10);
        end

        function piecewiseRejectsComponentsBeyondBoundaryWindow(testCase)
            [X, source] = affineStandards();
            template = patworks.adaptation.PiecewiseDirectStandardization( ...
                WindowLength=1, NumComponents=3);

            testCase.verifyError(@() template.fit(X, Metadata=struct('XSource', source)), ...
                'patworks:adaptation:TooManyComponents');
        end

        function spectralSpaceMapsAnAffineSharedLatentSignal(testCase)
            [X, source, Xtest, expected] = affineStandards();
            template = patworks.adaptation.SpectralSpaceTransform(NumComponents=1);

            fitted = template.fit(X, Metadata=struct('XSource', source));
            actual = fitted.transform(Xtest);

            testCase.verifyEqual(actual, expected, AbsTol=1e-10);
            testCase.verifySize(fitted.T, [5 5]);
        end

        function sstRejectsComponentsBeyondTheCentredRank(testCase)
            % Centring n standards leaves rank n-1. NumComponents=n used to
            % keep an arbitrary direction that changed with the row order.
            [X, source, Xtest] = noisyStandards();
            metadata = struct('XSource', source);
            full = patworks.adaptation.SpectralSpaceTransform(NumComponents=6);
            testCase.verifyError(@() full.fit(X, Metadata=metadata), ...
                'patworks:adaptation:TooManyComponents');

            largest = patworks.adaptation.SpectralSpaceTransform(NumComponents=5);
            fitted = largest.fit(X, Metadata=metadata);
            order = [3 1 6 2 5 4];
            permuted = largest.fit(X(order, :), Metadata=struct('XSource', source(order, :)));
            testCase.verifySize(fitted.P1, [5 30]);
            testCase.verifyEqual(transform(permuted, Xtest), transform(fitted, Xtest), AbsTol=1e-10);

            % Without centring the six standards support six components.
            uncentred = patworks.adaptation.SpectralSpaceTransform(NumComponents=6, WithMean=false);
            testCase.verifySize(uncentred.fit(X, Metadata=metadata).P1, [6 30]);

            % A small variation on a large offset: rounding of the means must
            % not count as a sixth direction.
            offset = struct('XSource', 1 + 1e-6*source);
            testCase.verifyError(@() full.fit(1 + 1e-6*X, Metadata=offset), ...
                'patworks:adaptation:TooManyComponents');
        end

        function sstRejectsComponentsBeyondTheRankOfTheStandards(testCase)
            % Two of six standards are scans of one sample: centred rank 4.
            [X, source] = noisyStandards();
            X(6, :) = X(5, :);
            source(6, :) = source(5, :);
            metadata = struct('XSource', source);
            template = patworks.adaptation.SpectralSpaceTransform(NumComponents=5);
            testCase.verifyError(@() template.fit(X, Metadata=metadata), ...
                'patworks:adaptation:TooManyComponents');
            supported = patworks.adaptation.SpectralSpaceTransform(NumComponents=4);
            testCase.verifySize(supported.fit(X, Metadata=metadata).P1, [4 30]);

            % The same standards as a small variation on a large offset.
            offset = struct('XSource', 1 + 1e-6*source);
            for withStd = [false true]
                template = patworks.adaptation.SpectralSpaceTransform(NumComponents=5, WithStd=withStd);
                testCase.verifyError(@() template.fit(1 + 1e-6*X, Metadata=offset), ...
                    'patworks:adaptation:TooManyComponents');
                supported = patworks.adaptation.SpectralSpaceTransform(NumComponents=4, WithStd=withStd);
                testCase.verifySize(supported.fit(1 + 1e-6*X, Metadata=offset).P1, [4 30]);
            end

            % One latent signal: a second component does not exist.
            [X, source] = affineStandards();
            template = patworks.adaptation.SpectralSpaceTransform(NumComponents=2);
            testCase.verifyError(@() template.fit(X, Metadata=struct('XSource', source)), ...
                'patworks:adaptation:TooManyComponents');
        end

        function spectralSpaceUsesPopulationDomainDeviations(testCase)
            [X, source, Xtest, expected] = affineStandards();
            template = patworks.adaptation.SpectralSpaceTransform( ...
                NumComponents=1, WithStd=true);

            fitted = template.fit(X, Metadata=struct('XSource', source));
            actual = fitted.transform(Xtest);

            testCase.verifyEqual(fitted.TargetStd, std(X, 1, 1), AbsTol=1e-12);
            testCase.verifyEqual(actual, expected, AbsTol=1e-10);
        end

        function spectralSpaceWarnsForConstantTargetVariables(testCase)
            template = patworks.adaptation.SpectralSpaceTransform( ...
                NumComponents=1, WithStd=true);
            metadata = struct('XSource', [1 3; 2 5; 3 7]);

            testCase.verifyWarning(@() template.fit([1 2; 1 4; 1 6], Metadata=metadata), ...
                'patworks:adaptation:ConstantTarget');
        end

        function spectralSpaceWarnsForConstantSourceVariables(testCase)
            template = patworks.adaptation.SpectralSpaceTransform( ...
                NumComponents=1, WithStd=true);
            metadata = struct('XSource', [3 2; 3 5; 3 8]);

            testCase.verifyWarning(@() template.fit([1 2; 2 4; 3 6], Metadata=metadata), ...
                'patworks:adaptation:ConstantSource');
        end

        function interpolationMatchesKnownValues(testCase, interpolationCase)
            template = patworks.adaptation.XAxisInterpolator( ...
                CommonXAxis=1:0.5:3, Method=interpolationCase.method);

            [actual, fitted] = template.fitTransform([1 4 9; 2 8 18], ...
                Metadata=struct('XAxis', [1 2 3]));

            testCase.verifyEqual(actual, ...
                [interpolationCase.expected; 2*interpolationCase.expected], AbsTol=1e-12);
            testCase.verifyEqual(fitted.NumFeaturesIn, 3);
            testCase.verifyEqual(fitted.NumFeaturesOut, 5);
        end

        function interpolationPreservesSingleRowOrientation(testCase, interpolationCase)
            template = patworks.adaptation.XAxisInterpolator( ...
                CommonXAxis=1:0.5:3, Method=interpolationCase.method);

            actual = template.fitTransform([1 4 9], Metadata=struct('XAxis', [1 2 3]));

            testCase.verifySize(actual, [1 5]);
            testCase.verifyEqual(actual, interpolationCase.expected, AbsTol=1e-12);
        end

        function interpolationSupportsPerRowAxes(testCase, interpolationCase)
            template = patworks.adaptation.XAxisInterpolator( ...
                CommonXAxis=[1 1.5 2], Method=interpolationCase.method);

            actual = template.fitTransform([1 3 5; 1 4 7], ...
                Metadata=struct('XAxis', [0 1 2; 1 2 3]));

            testCase.verifyEqual(actual, [3 4 5; 1 2.5 4], AbsTol=1e-12);
        end

        function interpolationAllowsEndpointFills(testCase, interpolationCase)
            template = patworks.adaptation.XAxisInterpolator( ...
                CommonXAxis=0:4, Method=interpolationCase.method, Left=[], Right=[]);

            actual = template.fitTransform([1 4 9], Metadata=struct('XAxis', [1 2 3]));

            testCase.verifyEqual(actual, [1 1 4 9 9], AbsTol=1e-12);
        end

        function interpolationDefaultsToNanOutsideInputAxis(testCase)
            template = patworks.adaptation.XAxisInterpolator(CommonXAxis=0:4);

            actual = template.fitTransform([1 4 9], Metadata=struct('XAxis', [1 2 3]));

            testCase.verifyTrue(all(isnan(actual([1 end]))));
            testCase.verifyEqual(actual(2:4), [1 4 9], AbsTol=1e-12);
        end

        function interpolationUpdatesCoordinatesAndNames(testCase)
            template = patworks.adaptation.XAxisInterpolator(CommonXAxis=[1 1.5 2]);
            fitted = template.fit([1 4 9]);

            actual = fitted.transformMetadata(struct('XAxis', [1 2 3], 'other', 7));

            testCase.verifyEqual(actual.XAxis, [1 1.5 2], AbsTol=1e-12);
            testCase.verifyEqual(actual.FeatureNames, ["x_1" "x_1.5" "x_2"]);
            testCase.verifyEqual(actual.other, 7);
            testCase.verifyEqual(fitted.getFeatureNamesOut(), actual.FeatureNames);
        end

        function interpolationRequiresPredictionAxisMetadata(testCase)
            template = patworks.adaptation.XAxisInterpolator(CommonXAxis=[1 2]);
            fitted = template.fit([1 4 9]);

            testCase.verifyError(@() fitted.transform([1 4 9]), ...
                'patworks:adaptation:MissingAxis');
        end

        function interpolationRejectsUnorderedPredictionCoordinates(testCase)
            template = patworks.adaptation.XAxisInterpolator(CommonXAxis=[1 2]);
            fitted = template.fit([1 4 9]);

            testCase.verifyError(@() fitted.transform([1 4 9], ...
                Metadata=struct('XAxis', [1 1 3])), 'patworks:adaptation:InvalidAxis');
        end

        function interpolationRejectsInvalidCommonGrid(testCase)
            % Descending grids are allowed; repeated values are not.
            template = patworks.adaptation.XAxisInterpolator(CommonXAxis=[1 2 2]);

            testCase.verifyError(@() template.fit([1 4 9]), ...
                'patworks:adaptation:InvalidAxis');
        end

        function interpolationResamplesAnotherInstrumentsGrid(testCase)
            % Fitted on 500-point spectra, the step resamples a 700-point
            % spectrum from another instrument onto its 700-point target
            % grid; the result must equal the closed-form function there.
            % Up to 0.20 transform rejected any width but the fit width.
            f = @(x) 0.5 + 0.3*x;      % reproduced exactly by every method
            source1 = linspace(0, 10, 500);
            source2 = linspace(-1, 11, 700);
            target = linspace(0, 10, 700);
            for method = ["linear" "cubic" "pchip"]
                template = patworks.adaptation.XAxisInterpolator( ...
                    CommonXAxis=target, Method=method, NJobs=1);
                fitted = template.fit(f(source1), Metadata=struct('XAxis', source1));
                X2 = [f(source2); 2*f(source2)];
                actual = fitted.transform(X2, Metadata=struct('XAxis', source2));
                testCase.verifySize(actual, [2 700]);
                testCase.verifyEqual(actual, [f(target); 2*f(target)], AbsTol=1e-12);
                testCase.verifyEqual(fitted.NumFeaturesIn, 500);
            end
            % Also inside a fitted Pipeline that starts with the step.
            pipeline = fit(patworks.Pipeline({ ...
                patworks.adaptation.XAxisInterpolator(CommonXAxis=target, NJobs=1), ...
                patworks.preprocessing.StandardScaler(WithStd=false)}), ...
                [f(source1); 3*f(source1)], Metadata=struct('XAxis', source1));
            out = pipeline.transform(X2, Metadata=struct('XAxis', source2));
            testCase.verifySize(out, [2 700]);
            % The width is still checked against the axis.
            testCase.verifyError(@() fitted.transform(X2(:, 1:699), ...
                Metadata=struct('XAxis', source2)), 'patworks:adaptation:AxisSize');
        end

        function interpolationRejectsZeroScheduling(testCase)
            testCase.verifyError(@() patworks.adaptation.XAxisInterpolator( ...
                CommonXAxis=[1 2], NJobs=0), 'patworks:parallel:InvalidNJobs');
        end

        function predefinedMetadataFunctionsUseRawFieldNames(testCase, helperCase)
            template = patworks.adaptation.MetadataFunctionTransformer( ...
                Func=helperCase.func, MetadataFields=helperCase.key);
            metadata = struct(char(helperCase.key), helperCase.value);

            actual = template.fitTransform([1 2 3; 4 5 6], Metadata=metadata);

            testCase.verifyEqual(actual, helperCase.expected, AbsTol=1e-12);
        end

        function metadataFunctionAcceptsQualifiedBuiltinHandle(testCase)
            template = patworks.adaptation.MetadataFunctionTransformer( ...
                Func=@patworks.adaptation.addOffset, MetadataFields="offset");

            actual = template.fitTransform([1 2], Metadata=struct('offset', 3));

            testCase.verifyEqual(actual, [4 5], AbsTol=1e-12);
        end

        function customFunctionReceivesOnlyDeclaredMetadata(testCase)
            template = patworks.adaptation.MetadataFunctionTransformer( ...
                Func=@(X, m) X + m.offset + 100*isfield(m, 'ignored'), MetadataFields="offset");

            actual = template.fitTransform([1 2], ...
                Metadata=struct('offset', 2, 'ignored', 7));

            testCase.verifyEqual(actual, [3 4], AbsTol=1e-12);
        end

        function fittingDoesNotExecuteCustomFunction(testCase)
            template = patworks.adaptation.MetadataFunctionTransformer( ...
                Func=@throwExecuted);

            fitted = template.fit([1 2]);

            testCase.verifyTrue(fitted.IsFitted);
            testCase.verifyError(@() fitted.transform([1 2]), 'test:FunctionExecuted');
        end

        function missingRequestedMetadataFailsDuringTransformation(testCase)
            template = patworks.adaptation.MetadataFunctionTransformer( ...
                Func="addOffset", MetadataFields="offset");
            fitted = template.fit([1 2]);

            testCase.verifyError(@() fitted.transform([1 2], Metadata=struct('Offset', 3)), ...
                'patworks:adaptation:MissingMetadata');
        end

        function callableMetadataDeclarationIsCheckedDuringFitting(testCase)
            template = patworks.adaptation.MetadataFunctionTransformer( ...
                Func="subtractReference", MetadataFields="offset");

            testCase.verifyError(@() template.fit([1 2]), ...
                'patworks:adaptation:FunctionSignature');
        end

        function duplicateMetadataNamesAreRejected(testCase)
            template = patworks.adaptation.MetadataFunctionTransformer( ...
                Func="addOffset", MetadataFields=["offset" "offset"]);

            testCase.verifyError(@() template.fit([1 2]), ...
                'patworks:adaptation:MetadataNames');
        end

        function reservedMetadataNamesAreRejected(testCase)
            template = patworks.adaptation.MetadataFunctionTransformer( ...
                Func=@(X, m) X, MetadataFields="X");

            testCase.verifyError(@() template.fit([1 2]), ...
                'patworks:adaptation:MetadataNames');
        end

        function validationCanBeDisabledForRawInputs(testCase)
            template = patworks.adaptation.MetadataFunctionTransformer( ...
                Func=@(X) X, Validate=false);
            raw = struct('arbitrary', {{'a', 'b'}});

            [actual, fitted] = template.fitTransform(raw);
            changedWidth = fitted.transform([1 NaN 3]);

            testCase.verifyEqual(actual, raw);
            testCase.verifyEqual(changedWidth, [1 NaN 3]);
            testCase.verifyEqual(fitted.NumFeaturesIn, 0);
        end

        function rawModeStillRequiresFitting(testCase)
            template = patworks.adaptation.MetadataFunctionTransformer( ...
                Func=@(X) X, Validate=false);

            testCase.verifyError(@() template.transform('raw input'), 'patworks:estimator:NotFitted');
        end

        function ordinaryTransformerDoesNotValidateCallableOutput(testCase)
            template = patworks.adaptation.MetadataFunctionTransformer(Func=@(X) X(:, 1));

            actual = template.fitTransform([1 2; 3 4]);

            testCase.verifyEqual(actual, [1; 3], AbsTol=1e-12);
        end

        function eagerValidationExecutesFunctionOnce(testCase)
            [func, getCount] = countedFunction();

            actual = patworks.adaptation.checkMetadataFunction(func, [1 2]);

            testCase.verifyEqual(actual, [1 2], AbsTol=1e-12);
            testCase.verifyEqual(getCount(), 1);
        end

        function eagerValidationEnforcesFeaturePreservation(testCase)
            testCase.verifyError(@() ...
                patworks.adaptation.checkMetadataFunction( ...
                @(X) X(:, 1), [1 2; 3 4]), 'patworks:adaptation:OutputContract');
        end

        function eagerValidationCanAllowChangedFeatureCount(testCase)
            actual = patworks.adaptation.checkMetadataFunction( ...
                @(X) X(:, 1), [1 2; 3 4], PreserveFeatures=false);

            testCase.verifyEqual(actual, [1; 3], AbsTol=1e-12);
        end

        function eagerValidationRejectsNonfiniteOutput(testCase)
            testCase.verifyError(@() ...
                patworks.adaptation.checkMetadataFunction( ...
                @(X) NaN(size(X)), [1 2]), 'patworks:adaptation:OutputContract');
        end

        function referenceDivisionRejectsZeroValues(testCase)
            testCase.verifyError(@() ...
                patworks.adaptation.divideByReference([1 2], [1 0]), ...
                'patworks:adaptation:ZeroReference');
        end
    end
end

function transformer = makeTransfer(kind)
    switch kind
        case "ds"
            transformer = patworks.adaptation.DirectStandardization();
        case "pds"
            transformer = patworks.adaptation.PiecewiseDirectStandardization();
        case "sst"
            transformer = patworks.adaptation.SpectralSpaceTransform();
    end
end

function [X, source, Xtest, expected] = affineStandards()
    offsets = 2:6;
    X = (1:6).'*(1:5) + offsets;
    Xtest = [7; 8]*(1:5) + offsets;
    source = 1.5*X + 0.1*(1:5);
    expected = 1.5*Xtest + 0.1*(1:5);
end

function [X, source, Xtest] = noisyStandards()
    % Six standards and four test spectra of three bands on two instruments.
    stream = RandStream('mt19937ar', 'Seed', 11);
    position = linspace(0, 1, 30);
    bands = [exp(-((position - 0.25)/0.10).^2); exp(-((position - 0.50)/0.15).^2); ...
        exp(-((position - 0.75)/0.08).^2)];
    primary = (0.2 + rand(stream, 10, 3))*bands + 0.01*randn(stream, 10, 30);
    secondary = 1.08*primary + 0.03*circshift(primary, 1, 2) + 0.02*sin(6*position) + ...
        0.005*randn(stream, 10, 30);
    X = secondary(1:6, :);
    source = primary(1:6, :);
    Xtest = secondary(7:10, :);
end

function [func, getCount] = countedFunction()
    count = 0;
    func = @apply;
    getCount = @readCount;

    function Y = apply(X, ~)
        count = count + 1;
        Y = X;
    end
    function value = readCount()
        value = count;
    end
end

function Y = throwExecuted(~,~) %#ok<STOUT>
    error('test:FunctionExecuted','Executed');
end
