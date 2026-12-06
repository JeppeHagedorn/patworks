classdef AdvancedTransferTest < matlab.unittest.TestCase
    %AdvancedTransferTest - Verify TOP, DOP, CCA transfer, DW-PDS and PDS background options
    %   Synthetic paired instruments: the secondary instrument sees bands
    %   shifted by 0.4 channel and broadened by 15 %, a 5 % gain, a 0.02
    %   offset and a 0.03 sloped baseline difference.

    properties
        Data
    end

    properties (TestParameter)
        method = struct('top', "top", 'dop', "dop", 'cca', "cca", ...
            'pds', "pds", 'dwpds', "dwpds")
    end

    methods (TestClassSetup)
        function drawInstruments(testCase)
            testCase.Data = pairedInstruments();
        end
    end

    methods (Test)
        function correctionReducesSpectralDifferenceAndRMSEP(testCase, method)
            d = testCase.Data;
            [secondary, primary, rmsep] = correctedTest(d, method);
            rawDifference = rmsDifference(d.test.Xs, d.test.Xp);
            rawRMSEP = rmsError(d.model.predict(d.test.Xs), d.test.y);

            testCase.verifyLessThan(rmsDifference(secondary, primary), 0.5*rawDifference);
            testCase.verifyLessThan(rmsep, 0.5*rawRMSEP);
        end

        function spectralDataKeepsAxis(testCase, method)
            d = testCase.Data;
            fitted = fitMethod(d, method);
            data = patworks.SpectralData(d.test.Xs, Axis=d.axis, AxisUnits="nm");

            output = fitted.transform(data);

            testCase.verifyClass(output, 'patworks.SpectralData');
            testCase.verifyEqual(output.Axis, d.axis);
            testCase.verifyEqual(output.X, fitted.transform(d.test.Xs), AbsTol=1e-12);
        end

        function topProjectionIsIdempotentAndOrthogonal(testCase)
            d = testCase.Data;
            fitted = fitMethod(d, "top");
            P = fitted.XLoadings;
            Y = fitted.transform(d.test.Xs);

            testCase.verifySize(P, [size(d.test.Xs, 2) 5]);
            testCase.verifyEqual(P.'*P, eye(5), AbsTol=1e-12);
            testCase.verifyEqual(fitted.transform(Y), Y, AbsTol=1e-12);
            testCase.verifyLessThan(max(abs(Y*P), [], 'all'), 1e-12);
            testCase.verifyEqual(fitted.SingularValues, ...
                sort(fitted.SingularValues, 'descend'));
        end

        function topRemovesTheTrainingDifferences(testCase)
            d = testCase.Data;
            fitted = fitMethod(d, "top");
            differences = d.transfer.Xp - d.transfer.Xs;
            [~, singular] = svd(differences, 'econ');
            singular = diag(singular);

            residual = norm(fitted.transform(differences), 'fro');

            % Eckart-Young: the residual equals the discarded singular values.
            testCase.verifyEqual(residual, norm(singular(6:end)), RelTol=1e-8);
        end

        function dopProjectionIsIdempotentAndOrthogonal(testCase)
            d = testCase.Data;
            fitted = fitMethod(d, "dop");
            P = fitted.XLoadings;
            Y = fitted.transform(d.test.Xs);

            testCase.verifyEqual(P.'*P, eye(size(P, 2)), AbsTol=1e-12);
            testCase.verifyEqual(fitted.transform(Y), Y, AbsTol=1e-12);
            testCase.verifyLessThan(max(abs(Y*P), [], 'all'), 1e-12);
        end

        function dopVirtualStandardsAreKernelAverages(testCase)
            d = testCase.Data;
            fitted = fitMethod(d, "dop");
            width = fitted.EffectiveKernelScale;
            expected = zeros(size(d.newCondition.Xs));
            for row = 1:size(expected, 1)
                weights = exp(-(d.newCondition.y(row) - d.calibration.y).^2 ...
                    / (2*width^2));
                expected(row, :) = (weights.'*d.calibration.Xp) / sum(weights);
            end

            testCase.verifyEqual(width, 0.03);
            testCase.verifyEqual(fitted.VirtualStandards, expected, AbsTol=1e-12);
        end

        function dopAutomaticWidthUsesSilvermanRule(testCase)
            d = testCase.Data;
            fitted = patworks.adaptation.DynamicOrthogonalProjection( ...
                NumComponents=3).fit(d.newCondition.Xs, d.newCondition.y, ...
                Metadata=dopMetadata(d));
            m = numel(d.calibration.y);

            testCase.verifyEqual(fitted.EffectiveKernelScale, ...
                1.06*std(d.calibration.y)*m^(-1/5), RelTol=1e-14);
        end

        function dopAcceptsSpectralDataResponses(testCase)
            d = testCase.Data;
            template = patworks.adaptation.DynamicOrthogonalProjection( ...
                NumComponents=7, KernelScale=0.03);
            data = patworks.SpectralData(d.newCondition.Xs, Axis=d.axis, ...
                Y=d.newCondition.y);

            fromData = template.fit(data, Metadata=dopMetadata(d));
            fromMatrix = template.fit(d.newCondition.Xs, d.newCondition.y, ...
                Metadata=dopMetadata(d));

            testCase.verifyEqual(fromData.XLoadings, fromMatrix.XLoadings, AbsTol=1e-14);
        end

        function ccaMapsAnAffineSharedLatentSignal(testCase)
            [X, source, Xtest, expected] = affineStandards();
            template = patworks.adaptation.CanonicalCorrelationTransfer(NumComponents=1);

            fitted = template.fit(X, Metadata=struct('XSource', source));

            testCase.verifyEqual(fitted.transform(Xtest), expected, AbsTol=1e-10);
            testCase.verifyEqual(fitted.CanonicalCorrelations, 1, AbsTol=1e-12);
        end

    end

    methods (Test, TestTags = {'Stochastic'})
        function ccaWithFullRankReproducesTheStandards(testCase)
            stream = RandStream("mt19937ar", "Seed", testSupport.seed(3));
            X = rand(stream, 6, 20);
            source = rand(stream, 6, 20);
            template = patworks.adaptation.CanonicalCorrelationTransfer(NumComponents=5);

            fitted = template.fit(X, Metadata=struct('XSource', source));

            testCase.verifyEqual(fitted.transform(X), source, AbsTol=1e-10);
            testCase.verifyLessThanOrEqual(fitted.CanonicalCorrelations, 1 + 1e-12);
        end
    end

    methods (Test)

        function ccaLimitsCanonicalPairs(testCase)
            d = testCase.Data;
            template = patworks.adaptation.CanonicalCorrelationTransfer( ...
                NumComponents=5, NumCanonical=2);

            fitted = template.fit(d.transfer.Xs, Metadata=struct('XSource', d.transfer.Xp));

            testCase.verifySize(fitted.Weights, [size(d.transfer.Xs, 2) 2]);
            testCase.verifySize(fitted.Loadings, [2 size(d.transfer.Xs, 2)]);
            testCase.verifyNumElements(fitted.CanonicalCorrelations, 2);
        end

        function ccaWarnsForRankDeficientStandards(testCase)
            [X, source] = affineStandards();
            template = patworks.adaptation.CanonicalCorrelationTransfer(NumComponents=3);

            testCase.verifyWarning(@() template.fit(X, Metadata=struct('XSource', source)), ...
                'patworks:adaptation:RankDeficientStandards');
        end

        function secondWindowOfOneIsPlainPDS(testCase)
            d = testCase.Data;
            metadata = struct('XSource', d.transfer.Xp);
            plain = patworks.adaptation.PiecewiseDirectStandardization( ...
                WindowLength=5, NumComponents=3, Scale=false).fit(d.transfer.Xs, ...
                Metadata=metadata);
            explicit = patworks.adaptation.PiecewiseDirectStandardization( ...
                WindowLength=5, NumComponents=3, Scale=false, ...
                PoolingWindow=1, BackgroundCorrection=true).fit( ...
                d.transfer.Xs, Metadata=metadata);

            testCase.verifyEqual(explicit.T, plain.T);
            testCase.verifyEqual(explicit.Bias, plain.Bias);
        end

        function doubleWindowPoolsShiftedWindows(testCase)
            d = testCase.Data;
            half = 5;
            variable = 40;
            fitted = patworks.adaptation.PiecewiseDirectStandardization( ...
                WindowLength=half, NumComponents=3, Scale=false, ...
                PoolingWindow=3).fit(d.transfer.Xs, ...
                Metadata=struct('XSource', d.transfer.Xp));
            predictors = [];
            response = [];
            for neighbour = variable-1:variable+1
                predictors = [predictors; d.transfer.Xs(:, neighbour-half:neighbour+half)]; %#ok<AGROW>
                response = [response; d.transfer.Xp(:, neighbour)]; %#ok<AGROW>
            end
            model = patworks.regression.PLS(NumComponents=3, Scale=false);
            model = model.fit(predictors, response);

            testCase.verifyEqual(fitted.T(variable-half:variable+half, variable), ...
                model.Coef(:), AbsTol=1e-10);
            testCase.verifyEqual(fitted.Bias(variable), ...
                model.YMean(1) - mean(predictors, 1)*model.Coef(:), AbsTol=1e-10);
        end

        function doubleWindowBandStorageMatchesDense(testCase)
            d = testCase.Data;
            metadata = struct('XSource', d.transfer.Xp);
            dense = patworks.adaptation.PiecewiseDirectStandardization( ...
                WindowLength=5, NumComponents=2, PoolingWindow=5).fit( ...
                d.transfer.Xs, Metadata=metadata);
            band = patworks.adaptation.PiecewiseDirectStandardization( ...
                WindowLength=5, NumComponents=2, PoolingWindow=5, ...
                Storage="band").fit(d.transfer.Xs, Metadata=metadata);

            testCase.verifyEqual(band.transform(d.test.Xs), ...
                dense.transform(d.test.Xs), AbsTol=1e-10);
        end

        function noBackgroundFitsThroughTheOrigin(testCase)
            profile = [1 3 2 5 4];
            X = (1:6).'*profile;
            source = 1.5*X;
            Xtest = [7; 8]*profile;
            for scale = [false true]
                fitted = patworks.adaptation.PiecewiseDirectStandardization( ...
                    WindowLength=1, NumComponents=1, Scale=scale, ...
                    BackgroundCorrection=false).fit(X, ...
                    Metadata=struct('XSource', source));

                testCase.verifyEqual(fitted.Bias, zeros(1, 5));
                testCase.verifyEqual(fitted.transform(Xtest), 1.5*Xtest, AbsTol=1e-10);
            end
        end

        function backgroundCorrectionCapturesAnOffset(testCase)
            [X, source, Xtest, expected] = affineStandards();
            metadata = struct('XSource', source);
            withBackground = patworks.adaptation.PiecewiseDirectStandardization( ...
                WindowLength=1, NumComponents=1, BackgroundCorrection=true).fit( ...
                X, Metadata=metadata);
            withoutBackground = patworks.adaptation.PiecewiseDirectStandardization( ...
                WindowLength=1, NumComponents=1, BackgroundCorrection=false).fit( ...
                X, Metadata=metadata);

            testCase.verifyEqual(withBackground.transform(Xtest), expected, AbsTol=1e-10);
            testCase.verifyEqual(withoutBackground.Bias, zeros(1, 5));
        end

        function absentSourceWarnsAndActsAsIdentity(testCase)
            templates = {patworks.adaptation.TransferOrthogonalProjection(), ...
                patworks.adaptation.CanonicalCorrelationTransfer()};
            for k = 1:numel(templates)
                template = templates{k};
                testCase.verifyWarning(@() template.fit([1 2; 3 4]), ...
                    'patworks:adaptation:MissingSource');
            end
            dop = patworks.adaptation.DynamicOrthogonalProjection();
            testCase.verifyWarning(@() dop.fit([1 2; 3 4], [1; 2]), ...
                'patworks:adaptation:MissingSource');

            testCase.applyFixture(matlab.unittest.fixtures.SuppressedWarningsFixture( ...
                'patworks:adaptation:MissingSource'));
            templates{end+1} = dop;
            for k = 1:numel(templates)
                fitted = templates{k}.fit([1 2; 3 4], [1; 2]);
                testCase.verifyEqual(fitted.transform([5 6]), [5 6], AbsTol=1e-12);
                testCase.verifyFalse(fitted.SourceProvided);
            end
        end

        function invalidInputsRaiseAdaptationErrors(testCase)
            d = testCase.Data;
            pairs = struct('XSource', d.transfer.Xp);
            Xs = d.transfer.Xs;

            testCase.verifyError(@() patworks.adaptation.TransferOrthogonalProjection( ...
                Basis="differences", NumComponents=13).fit(Xs, Metadata=pairs), ...
                'patworks:adaptation:TooManyComponents');
            testCase.verifyError(@() patworks.adaptation.TransferOrthogonalProjection( ...
                NumComponents=2).fit(Xs, Metadata=pairs), ...
                'patworks:adaptation:TooManyComponents');
            top = patworks.adaptation.TransferOrthogonalProjection();
            testCase.verifyError(@() top.fit(Xs(1:5, :), Metadata=pairs), ...
                'patworks:adaptation:SourceSize');
            testCase.verifyError(@() patworks.adaptation.CanonicalCorrelationTransfer( ...
                NumComponents=12).fit(Xs, Metadata=pairs), ...
                'patworks:adaptation:TooManyComponents');
            testCase.verifyError(@() patworks.adaptation.CanonicalCorrelationTransfer( ...
                NumCanonical=1.5), 'patworks:adaptation:InvalidComponents');
            testCase.verifyError(@() patworks.adaptation.PiecewiseDirectStandardization( ...
                PoolingWindow=2), 'patworks:adaptation:EvenSecondWindow');

            dop = patworks.adaptation.DynamicOrthogonalProjection(KernelScale=0.03);
            newX = d.newCondition.Xs;
            newY = d.newCondition.y;
            metadata = dopMetadata(d);
            testCase.verifyError(@() dop.fit(newX, Metadata=metadata), ...
                'patworks:adaptation:MissingResponses');
            testCase.verifyError(@() dop.fit(newX, newY(1:end-1), Metadata=metadata), ...
                'patworks:adaptation:InvalidResponses');
            testCase.verifyError(@() dop.fit(newX, newY, ...
                Metadata=struct('XSource', d.calibration.Xp)), ...
                'patworks:adaptation:MissingSourceResponses');
            testCase.verifyError(@() dop.fit(newX, newY, Metadata=struct( ...
                'XSource', d.calibration.Xp(:, 1:10), 'YSource', d.calibration.y)), ...
                'patworks:adaptation:SourceWidth');
            testCase.verifyError(@() patworks.adaptation.DynamicOrthogonalProjection( ...
                NumComponents=16).fit(newX, newY, Metadata=metadata), ...
                'patworks:adaptation:TooManyComponents');
            testCase.verifyError(@() patworks.adaptation.DynamicOrthogonalProjection( ...
                KernelScale=-1), 'patworks:adaptation:InvalidKernelWidth');
        end
    end
end

function d = pairedInstruments()
    stream = RandStream("mt19937ar", "Seed", 20261205);
    count = 120;
    channel = 1:count;
    ramp = (channel - 1)/(count - 1);
    centers = [35; 60; 88];
    widths = [6; 8; 5];
    primaryBands = exp(-(channel - centers).^2 ./ (2*widths.^2));
    secondaryBands = exp(-(channel - centers - 0.4).^2 ./ (2*(1.15*widths).^2));
    draw = @(n, low, high) drawPairs(stream, n, low, high, ...
        primaryBands, secondaryBands, ramp);
    d.axis = 1100 + 2*(channel - 1);
    d.transfer = draw(12, 0, 1);
    d.calibration = draw(40, 0, 1);
    d.test = draw(25, 0.1, 0.9);
    d.newCondition = draw(15, 0.1, 0.9);
    model = patworks.regression.PLS(NumComponents=5, Scale=false);
    d.model = model.fit(d.calibration.Xp, d.calibration.y);
end

function pairs = drawPairs(stream, n, low, high, primaryBands, secondaryBands, ramp)
    concentration = rand(stream, n, 3);
    concentration(:, 1) = low + (high - low)*concentration(:, 1);
    baseline = 0.1*rand(stream, n, 1) + 0.1*rand(stream, n, 1).*ramp;
    count = numel(ramp);
    pairs.Xp = concentration*primaryBands + baseline + 1e-4*randn(stream, n, count);
    pairs.Xs = 1.05*(concentration*secondaryBands + baseline) + 0.02 + ...
        0.03*ramp + 1e-4*randn(stream, n, count);
    pairs.y = concentration(:, 1);
end

function fitted = fitMethod(d, method)
    pairs = struct('XSource', d.transfer.Xp);
    switch method
        case "top"
            fitted = patworks.adaptation.TransferOrthogonalProjection( ...
                Basis="differences", NumComponents=5).fit(d.transfer.Xs, Metadata=pairs);
        case "dop"
            fitted = patworks.adaptation.DynamicOrthogonalProjection( ...
                NumComponents=7, KernelScale=0.03).fit(d.newCondition.Xs, ...
                d.newCondition.y, Metadata=dopMetadata(d));
        case "cca"
            fitted = patworks.adaptation.CanonicalCorrelationTransfer( ...
                NumComponents=5).fit(d.transfer.Xs, Metadata=pairs);
        case "pds"
            fitted = patworks.adaptation.PiecewiseDirectStandardization( ...
                WindowLength=5, NumComponents=3, Scale=false).fit( ...
                d.transfer.Xs, Metadata=pairs);
        case "dwpds"
            fitted = patworks.adaptation.PiecewiseDirectStandardization( ...
                WindowLength=5, NumComponents=3, Scale=false, ...
                PoolingWindow=3).fit(d.transfer.Xs, Metadata=pairs);
    end
end

function [secondary, primary, rmsep] = correctedTest(d, method)
    fitted = fitMethod(d, method);
    secondary = fitted.transform(d.test.Xs);
    if any(method == ["top", "dop"])
        % Orthogonal projections are applied to both instruments and the
        % primary model is refitted on projected calibration spectra.
        primary = fitted.transform(d.test.Xp);
        model = patworks.regression.PLS(NumComponents=5, Scale=false);
        model = model.fit(fitted.transform(d.calibration.Xp), d.calibration.y);
    else
        primary = d.test.Xp;
        model = d.model;
    end
    rmsep = rmsError(model.predict(secondary), d.test.y);
end

function metadata = dopMetadata(d)
    metadata = struct('XSource', d.calibration.Xp, 'YSource', d.calibration.y);
end

function value = rmsDifference(A, B)
    value = sqrt(mean((A - B).^2, 'all'));
end

function value = rmsError(prediction, truth)
    value = sqrt(mean((prediction(:) - truth(:)).^2));
end

function [X, source, Xtest, expected] = affineStandards()
    offsets = 2:6;
    X = (1:6).'*(1:5) + offsets;
    Xtest = [7; 8]*(1:5) + offsets;
    source = 1.5*X + 0.1*(1:5);
    expected = 1.5*Xtest + 0.1*(1:5);
end
