classdef InvarianceTest < matlab.unittest.TestCase
    %InvarianceTest - Mathematical invariances of models, preprocessing and validation
    %   Each test states a property that must hold exactly in exact
    %   arithmetic and checks it to a tight tolerance on seeded synthetic
    %   data: row order, column offsets, response and column scaling for the
    %   linear models; scale and offset invariance of row-wise normalizers;
    %   leak-free group splits and out-of-fold predictions; Pipeline
    %   equivalence with manual chaining; SpectralData versus matrix input.
    %   The global random stream is never used.

    properties (TestParameter)
        % Names resolved by InvarianceTest.makeModel / makeNormalizer.
        Model = struct('PLS', "PLS", 'PLSScaled', "PLSScaled", 'PCR', "PCR", ...
            'PCRScaled', "PCRScaled", 'MLR', "MLR", 'MLRScaled', "MLRScaled")
        ScaledModel = struct('PLSScaled', "PLSScaled", 'PCRScaled', "PCRScaled", ...
            'MLR', "MLR", 'MLRScaled', "MLRScaled")
        RowNormalizer = struct('SNV', "SNV", 'MSC', "MSC", 'VectorNormalizer', "VectorNormalizer")
        SplitSeed = struct('Seed1', 1, 'Seed2', 2, 'Seed3', 3, 'Seed2300', 2300)
    end

    properties (Constant, Access = private)
        Tol = 1e-10
    end

    methods (Test)
        function rowPermutationGivesTheSameRegressionModel(testCase, Model)
            % Least squares, PCA and PLS are built from the cross-product
            % sums X'X and X'y (after centring on the column means), which
            % do not depend on the order of the rows.
            [X, y, Xtest] = InvarianceTest.data(startsWith(Model, "MLR"));
            order = randperm(RandStream('mt19937ar', 'Seed', 11), size(X, 1));
            template = InvarianceTest.makeModel(Model);
            a = fit(template, X, y);
            b = fit(template, X(order, :), y(order));
            testCase.verifyEqual(b.Coef, a.Coef, AbsTol=testCase.Tol, RelTol=testCase.Tol);
            testCase.verifyEqual(b.Intercept, a.Intercept, AbsTol=testCase.Tol, RelTol=testCase.Tol);
            testCase.verifyEqual(predict(b, Xtest), predict(a, Xtest), AbsTol=testCase.Tol, RelTol=testCase.Tol);
            if isprop(a, 'XLoadings') && ~isempty(a.XLoadings)
                testCase.verifyEqual(InvarianceTest.alignSigns(b.XLoadings, a.XLoadings), a.XLoadings, ...
                    AbsTol=testCase.Tol, RelTol=testCase.Tol);
            end
        end

        function columnOffsetDoesNotChangeCentredPredictions(testCase, Model)
            % Mean centring subtracts the calibration column means, so adding
            % the same constant to a column of the calibration and the test
            % spectra cancels before the model sees the data (the column
            % standard deviations are unchanged too).
            [X, y, Xtest] = InvarianceTest.data(startsWith(Model, "MLR"));
            offset = 5 + 10 * rand(RandStream('mt19937ar', 'Seed', 12), 1, size(X, 2));
            template = InvarianceTest.makeModel(Model);
            a = fit(template, X, y);
            b = fit(template, X + offset, y);
            testCase.verifyEqual(predict(b, Xtest + offset), predict(a, Xtest), ...
                AbsTol=1e-8, RelTol=1e-8);
        end

        function scalingTheResponseScalesThePredictions(testCase, Model)
            % The fitted coefficients are linear in y (PLS1 weights are
            % proportional to X'y, so their direction does not change for
            % k > 0), hence predictions are linear in y.
            [X, y, Xtest] = InvarianceTest.data(startsWith(Model, "MLR"));
            k = 3.7;
            template = InvarianceTest.makeModel(Model);
            a = fit(template, X, y);
            b = fit(template, X, k * y);
            testCase.verifyEqual(predict(b, Xtest), k * predict(a, Xtest), ...
                AbsTol=testCase.Tol, RelTol=testCase.Tol);
        end

        function rescalingAColumnDoesNotChangeAutoscaledPredictions(testCase, ScaledModel)
            % Autoscaling divides each column by its calibration standard
            % deviation, which absorbs any positive column factor applied to
            % calibration and test data alike. MLR is invariant without
            % scaling because least squares rescales the coefficient instead.
            [X, y, Xtest] = InvarianceTest.data(startsWith(ScaledModel, "MLR"));
            factors = 0.1 + 20 * rand(RandStream('mt19937ar', 'Seed', 13), 1, size(X, 2));
            template = InvarianceTest.makeModel(ScaledModel);
            a = fit(template, X, y);
            b = fit(template, X .* factors, y);
            testCase.verifyEqual(predict(b, Xtest .* factors), predict(a, Xtest), ...
                AbsTol=1e-8, RelTol=1e-8);
        end

        function pcaIsInvariantToRowOrderAndColumnOffsets(testCase)
            % The covariance matrix (hence its eigenvectors) is a sum over
            % rows of centred outer products: row order and column offsets
            % do not enter. Loadings are compared up to sign.
            [X, ~, Xtest] = InvarianceTest.data(false);
            order = randperm(RandStream('mt19937ar', 'Seed', 14), size(X, 1));
            offset = 3 * rand(RandStream('mt19937ar', 'Seed', 15), 1, size(X, 2));
            template = patworks.decomposition.PCA(NumComponents=3);
            a = fit(template, X);
            b = fit(template, X(order, :));
            c = fit(template, X + offset);
            testCase.verifyEqual(InvarianceTest.alignSigns(b.XLoadings, a.XLoadings), a.XLoadings, ...
                AbsTol=testCase.Tol);
            testCase.verifyEqual(InvarianceTest.alignSigns(c.XLoadings, a.XLoadings), a.XLoadings, ...
                AbsTol=1e-8);
            scoresA = transform(a, Xtest);
            scoresC = transform(c, Xtest + offset);
            signs = sign(sum(c.XLoadings .* a.XLoadings, 1));
            testCase.verifyEqual(scoresC .* signs, scoresA, AbsTol=1e-8);
            testCase.verifyEqual(InvarianceTest.alignSigns(b.XScores, a.XScores(order, :)), ...
                a.XScores(order, :), AbsTol=testCase.Tol);
        end

        function rowNormalizerIgnoresSpectrumScale(testCase, RowNormalizer)
            % SNV divides by the spectrum's own standard deviation, MSC by
            % the slope of its regression on the reference, the vector
            % normalizer by its own norm: a positive factor on one spectrum
            % cancels. SNV and MSC also remove an additive offset (the mean,
            % or the intercept of the regression on the reference).
            [X, ~, Xtest] = InvarianceTest.data(false);
            stream = RandStream('mt19937ar', 'Seed', 16);
            factors = 0.2 + 5 * rand(stream, size(Xtest, 1), 1);
            offsets = 10 * randn(stream, size(Xtest, 1), 1);
            template = InvarianceTest.makeNormalizer(RowNormalizer);
            removesOffset = RowNormalizer ~= "VectorNormalizer";
            fitted = fit(template, X);
            reference = InvarianceTest.asMatrix(transform(fitted, Xtest));
            scaled = InvarianceTest.asMatrix(transform(fitted, Xtest .* factors));
            testCase.verifyEqual(scaled, reference, AbsTol=testCase.Tol, RelTol=testCase.Tol);
            if removesOffset
                shifted = InvarianceTest.asMatrix(transform(fitted, Xtest .* factors + offsets));
                testCase.verifyEqual(shifted, reference, AbsTol=1e-9, RelTol=1e-9);
            end
        end

        function groupSplitsNeverShareAGroup(testCase, SplitSeed)
            % Group k-fold assigns whole groups to folds: a group in a test
            % fold has no rows left for training, and every row is tested
            % exactly once.
            n = 41;
            groups = repelem((1:9).', [5 4 6 3 5 4 6 4 4]);
            groups = groups(randperm(RandStream('mt19937ar', 'Seed', 17), n));
            splits = patworks.modelSelection.makeSplits(n, Method="group", Groups=groups, ...
                NumFolds=4, Seed=SplitSeed);
            tested = zeros(n, 1);
            for k = 1:numel(splits)
                trainRows = splits(k).TrainIndices;
                testRows = splits(k).TestIndices;
                testCase.verifyEmpty(intersect(groups(trainRows), groups(testRows)), ...
                    sprintf('Fold %d shares a group between training and test.', k));
                testCase.verifyEmpty(intersect(trainRows, testRows));
                testCase.verifyEqual(sort([trainRows(:); testRows(:)]), (1:n).');
                tested(testRows) = tested(testRows) + 1;
            end
            testCase.verifyEqual(tested, ones(n, 1));
        end

        function outOfFoldPredictionsNeverSeeTheirRow(testCase, SplitSeed)
            % A row's out-of-fold prediction must come from a model whose
            % training rows exclude it. The recording estimator predicts 1
            % for rows it was trained on, so every out-of-fold value is 0.
            n = 30;
            stream = RandStream('mt19937ar', 'Seed', 18);
            X = [(1:n).', randn(stream, n, 3)];
            y = randn(stream, n, 1);
            groups = repelem((1:6).', 5);
            kfold = patworks.modelSelection.makeSplits(n, NumFolds=5, Seed=SplitSeed);
            grouped = patworks.modelSelection.makeSplits(n, Method="group", Groups=groups, ...
                NumFolds=3, Seed=SplitSeed);
            venetian = patworks.modelSelection.makeSplits(n, Method="venetian", NumFolds=4);
            designs = {kfold, grouped, venetian};
            for d = 1:numel(designs)
                result = patworks.modelSelection.crossValidate(testSupport.RowRecordingRegressor(), ...
                    X, y, Splits=designs{d}, Scoring="rmse", NJobs=1);
                testCase.verifyEqual(result.OutOfFoldPredictions, zeros(n, 1), ...
                    sprintf('Design %d leaked a training row into its own prediction.', d));
            end
        end

        function pipelineFitEqualsManualChaining(testCase)
            % fit(Pipeline) fits each step on the output of the previous
            % fitted steps; doing the same by hand gives the same model.
            [X, y, Xtest] = InvarianceTest.data(false);
            steps = {patworks.preprocessing.SNV(), patworks.preprocessing.StandardScaler(), ...
                patworks.regression.PLS(NumComponents=3)};
            pipeline = fit(patworks.Pipeline(steps), X, y);
            [Z1, snv] = fitTransform(steps{1}, X);
            [Z2, scaler] = fitTransform(steps{2}, InvarianceTest.asMatrix(Z1));
            model = fit(steps{3}, InvarianceTest.asMatrix(Z2), y);
            manual = predict(model, InvarianceTest.asMatrix(transform(scaler, ...
                InvarianceTest.asMatrix(transform(snv, Xtest)))));
            testCase.verifyEqual(InvarianceTest.asMatrix(predict(pipeline, Xtest)), manual, ...
                AbsTol=1e-12, RelTol=1e-12);
        end

        function spectralDataAndMatrixGiveTheSameModels(testCase)
            % SpectralData only carries metadata around the same matrix, so
            % fitted models and their outputs must be identical.
            [X, y, Xtest] = InvarianceTest.data(false);
            labels = categorical(repmat(["a"; "b"; "c"], size(X, 1) / 3, 1));
            calibration = patworks.SpectralData(X, Y=y, Samples=table(labels, VariableNames={'Class'}));
            held = patworks.SpectralData(Xtest);

            plsTemplate = patworks.regression.PLS(NumComponents=3);
            fromMatrix = fit(plsTemplate, X, y);
            fromData = fit(plsTemplate, calibration);
            testCase.verifyEqual(InvarianceTest.asMatrix(predict(fromData, held)), ...
                predict(fromMatrix, Xtest), AbsTol=1e-12);

            pcaTemplate = patworks.decomposition.PCA(NumComponents=3);
            fromMatrix = fit(pcaTemplate, X);
            fromData = fit(pcaTemplate, calibration);
            testCase.verifyEqual(InvarianceTest.asMatrix(transform(fromData, held)), ...
                transform(fromMatrix, Xtest), AbsTol=1e-12);

            plsda = patworks.classification.PLSDA(NumComponents=3);
            fromMatrix = fit(plsda, X, labels);
            fromData = fit(plsda, calibration);
            testCase.verifyEqual(predict(fromData, held), predict(fromMatrix, Xtest));
            testCase.verifyEqual(InvarianceTest.asMatrix(decisionFunction(fromData, held)), ...
                InvarianceTest.asMatrix(decisionFunction(fromMatrix, Xtest)), AbsTol=1e-12);
        end
    end

    methods (Static, Access = private)
        function [X, y, Xtest] = data(fewVariables)
            % Smooth synthetic spectra (or a few process variables for MLR).
            stream = RandStream('mt19937ar', 'Seed', 2024);
            n = 30;
            if fewVariables
                p = 6;
                X = randn(stream, n, p) * diag(1:p) + 2;
                Xtest = randn(stream, 9, p) * diag(1:p) + 2;
                y = X * (1:p).' / 10 + 0.05 * randn(stream, n, 1);
                return
            end
            p = 60;
            position = linspace(0, 1, p);
            bands = [exp(-((position - 0.3) / 0.08).^2); exp(-((position - 0.55) / 0.1).^2); ...
                exp(-((position - 0.8) / 0.06).^2); position];
            amounts = rand(stream, n + 9, size(bands, 1));
            spectra = amounts * bands + 0.01 * randn(stream, n + 9, p) + 0.5;
            X = spectra(1:n, :);
            Xtest = spectra(n + 1:end, :);
            y = amounts(1:n, 1) + 0.01 * randn(stream, n, 1);
        end

        function template = makeModel(name)
            switch name
                case "PLS"
                    template = patworks.regression.PLS(NumComponents=3);
                case "PLSScaled"
                    template = patworks.regression.PLS(NumComponents=3, Scale=true);
                case "PCR"
                    template = patworks.regression.PCR(NumComponents=3, NJobs=1);
                case "PCRScaled"
                    template = patworks.regression.PCR(NumComponents=3, Scale=true, NJobs=1);
                case "MLR"
                    template = patworks.regression.MLR(NJobs=1);
                otherwise
                    template = patworks.regression.MLR(Scale=true, NJobs=1);
            end
        end

        function template = makeNormalizer(name)
            switch name
                case "SNV"
                    template = patworks.preprocessing.SNV();
                case "MSC"
                    template = patworks.preprocessing.MSC();
                otherwise
                    template = patworks.preprocessing.VectorNormalizer();
            end
        end

        function aligned = alignSigns(values, reference)
            % Flip columns of VALUES to agree in sign with REFERENCE.
            signs = sign(sum(values .* reference, 1));
            signs(signs == 0) = 1;
            aligned = values .* signs;
        end

        function X = asMatrix(value)
            if isa(value, 'patworks.SpectralData')
                X = value.X;
            else
                X = value;
            end
        end
    end
end
