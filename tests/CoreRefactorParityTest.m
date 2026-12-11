classdef CoreRefactorParityTest < matlab.unittest.TestCase
    %CoreRefactorParityTest - Pre-refactor numerical & contract parity guards
    %   Verifies value-class immutability, fit/transform equivalence (<= 1e-13),
    %   deterministic reproducibility, non-orthogonal latent T2 geometry,
    %   leakage-free fold isolation, and end-to-end Pipeline composition
    %   across all 12 core PATworks chemometric subpackages.

    properties (Constant, Access = private)
        Seed = 20261202
        RelTol = 1e-13
    end

    methods (TestMethodSetup)
        function seedDeterministically(testCase)
            prior = rng();
            serialScope = patworks.internal.serialExecutionScope(1);
            testCase.addTeardown(@() delete(serialScope));
            testCase.addTeardown(@() rng(prior));
            rng(CoreRefactorParityTest.Seed, "twister");
        end
    end

    methods (Test)
        function preprocessingScaleScatterSmoothBaselineDerivativeParity(testCase)
            [X, Xtest, axis] = CoreRefactorParityTest.spectralData();
            meta = struct("XAxis", axis, "XAxisUnits", "nm", ...
                "GroupLabels", repelem(["G1"; "G2"; "G3"], 12));
            metaTest = struct("XAxis", axis, "XAxisUnits", "nm", ...
                "GroupLabels", repelem(["G1"; "G2"], 6));

            % +preprocessing: FittedImputer (mean, median, constant)
            Xmiss = X;
            Xmiss(2, 5) = NaN;
            Xmiss(7, 19) = NaN;
            for strategy = ["mean", "median", "constant"]
                imp = patworks.preprocessing.FittedImputer( ...
                    Strategy=strategy, FillValue=0.25);
                [Xt1, fitted1] = imp.fitTransform(Xmiss);
                fitted2 = imp.fit(Xmiss);
                Xt2 = fitted2.transform(Xmiss);
                testCase.verifyFalse(imp.IsFitted);
                testCase.verifyTrue(fitted1.IsFitted);
                CoreRefactorParityTest.assertClose(testCase, Xt1, Xt2, ...
                    CoreRefactorParityTest.RelTol);
                testCase.verifyFalse(any(isnan(Xt1), "all"));
            end

            % +preprocessing: SpectralBandFeatures + normalizationReport
            bands = [axis(4), axis(16); axis(24), axis(38)];
            bandFeat = patworks.preprocessing.SpectralBandFeatures( ...
                Bands=bands, BandNames=["PeakA", "PeakB"], ...
                Measures=["area", "height"]);
            [Bf1, fittedBand] = bandFeat.fitTransform(X, [], Metadata=meta);
            fittedBand2 = bandFeat.fit(X, [], Metadata=meta);
            Bf2 = fittedBand2.transform(X, Metadata=meta);
            testCase.verifyFalse(bandFeat.IsFitted);
            testCase.verifyTrue(fittedBand.IsFitted);
            CoreRefactorParityTest.assertClose(testCase, Bf1, Bf2, ...
                CoreRefactorParityTest.RelTol);
            testCase.verifySize(Bf1, [size(X, 1), 4]);

            snvFitted = patworks.preprocessing.SNV().fit(X);
            [normRep, Xnorm] = patworks.preprocessing.normalizationReport( ...
                snvFitted, Xtest, Metadata=struct("XAxis", axis, "XAxisUnits", "nm"));
            testCase.verifyEqual(height(normRep.Scans), size(Xtest, 1));
            CoreRefactorParityTest.assertClose(testCase, Xnorm, ...
                snvFitted.transform(Xtest), CoreRefactorParityTest.RelTol);

            % +preprocessing affine scalers: fitTransform == fit.transform & inverseTransform roundtrip
            affineScalers = {
                patworks.preprocessing.MeanCenter()
                patworks.preprocessing.StandardScaler()
                patworks.preprocessing.StandardScaler(WithMean=true, WithStd=false)
                patworks.preprocessing.ParetoScaler()
                patworks.preprocessing.PoissonScaler()
                patworks.preprocessing.MinMaxScaler()
            };
            for k = 1:numel(affineScalers)
                CoreRefactorParityTest.verifyTransformerContract( ...
                    testCase, affineScalers{k}, X, Xtest);
                [~, sc] = affineScalers{k}.fitTransform(X);
                Xrec = sc.inverseTransform(sc.transform(Xtest));
                CoreRefactorParityTest.assertClose(testCase, Xrec, Xtest, 1e-12);
            end

            rowScalers = {
                patworks.preprocessing.RangeNormalizer()
                patworks.preprocessing.VectorNormalizer()
                patworks.preprocessing.PeakNormalizer(Point=10)
                patworks.preprocessing.BandNormalizer(Start=5, End=25)
                patworks.preprocessing.BandNormalizer(Start=axis(5), End=axis(25), ...
                    Axis=axis, Aggregation="area", BaselineCorrection=true)
                patworks.preprocessing.CenteredVectorNormalizer()
                patworks.preprocessing.PQN()
            };
            for k = 1:numel(rowScalers)
                CoreRefactorParityTest.verifyTransformerContract( ...
                    testCase, rowScalers{k}, X, Xtest);
            end

            gc = patworks.preprocessing.GroupCenter(Mode="within", PooledScale=true);
            [Xg1, gcFit1] = gc.fitTransform(X, [], Metadata=meta);
            gcFit2 = gc.fit(X, [], Metadata=meta);
            Xg2 = gcFit2.transform(X, Metadata=meta);
            testCase.verifyFalse(gc.IsFitted);
            CoreRefactorParityTest.assertClose(testCase, Xg1, Xg2, ...
                CoreRefactorParityTest.RelTol);
            CoreRefactorParityTest.assertClose(testCase, ...
                gcFit1.inverseTransform(gcFit1.transform(Xtest, Metadata=metaTest), ...
                Metadata=metaTest), Xtest, 1e-12);

            % +preprocessing scatter normalizers
            interferent = sin(linspace(0, 3*pi, size(X, 2)));
            w = 0.5 + 0.5 * cos(linspace(0, pi, size(X, 2))).^2;
            scatterSteps = {
                patworks.preprocessing.SNV()
                patworks.preprocessing.RNV()
                patworks.preprocessing.SubsetSNV(Variables=4:36)
                patworks.preprocessing.MSC(Method="mean")
                patworks.preprocessing.MSC(Method="median", Weights=w)
                patworks.preprocessing.EMSC( ...
                    Order=2, Interferences=interferent, Weights=w)
                patworks.preprocessing.VSN( ...
                    NumParameters=2, ResidualTolerance=0.05, NumCouples=20, ...
                    NumIterations=15, Seed=2300, NJobs=1)
            };
            for k = 1:numel(scatterSteps)
                CoreRefactorParityTest.verifyTransformerContract( ...
                    testCase, scatterSteps{k}, X, Xtest);
            end

            % +preprocessing smoothing filters
            smoothSteps = {
                patworks.preprocessing.SavGol(Window=7, PolyOrder=2)
                patworks.preprocessing.WhittakerFilter(Lambda=1e3, Solver="banded", NJobs=1)
                patworks.preprocessing.WhittakerFilter(Lambda=1e3, Solver="sparse", NJobs=1)
                patworks.preprocessing.MeanFilter(Window=5, PaddingMode="nearest")
                patworks.preprocessing.MedianFilter(Window=5, PaddingMode="nearest", NJobs=1)
                patworks.preprocessing.HampelFilter(Window=7, Threshold=3)
                patworks.preprocessing.ModifiedSincFilter(Window=11, N=6, Alpha=4)
            };
            for k = 1:numel(smoothSteps)
                CoreRefactorParityTest.verifyTransformerContract( ...
                    testCase, smoothSteps{k}, X, Xtest);
            end

            % +preprocessing baseline correction
            refSpec = mean(X, 1) * 0.2;
            baselineSteps = {
                patworks.preprocessing.AirPLS(Lambda=1e4, MaxIterations=30, ...
                    MaxIterationsAfterWarmStart=15, NJobs=1)
                patworks.preprocessing.AsLS(Lambda=1e4, Asymmetry=0.01, ...
                    MaxIterations=30, MaxIterationsAfterWarmStart=15, NJobs=1)
                patworks.preprocessing.ArPLS(Lambda=1e4, Tolerance=0.01, ...
                    MaxIterations=30, MaxIterationsAfterWarmStart=15, NJobs=1)
                patworks.preprocessing.PolynomialBaseline(Order=2, Indices=[1:6, 40:48])
                patworks.preprocessing.LinearBaseline()
                patworks.preprocessing.ConstantBaseline(Start=1, End=5)
                patworks.preprocessing.RubberbandBaseline()
                patworks.preprocessing.SplineBaseline(Indices=[1, 16, 32, 48])
                patworks.preprocessing.NonNegativeClip()
                patworks.preprocessing.ReferenceBaseline(Reference=refSpec, ScaleReference=true)
            };
            for k = 1:numel(baselineSteps)
                CoreRefactorParityTest.verifyTransformerContract( ...
                    testCase, baselineSteps{k}, X, Xtest);
            end

            % +preprocessing spectral derivatives
            derivSteps = {
                patworks.preprocessing.SavGol(Window=7, PolyOrder=2, Derivative=1)
                patworks.preprocessing.SavGol(Window=9, PolyOrder=3, Derivative=2)
                patworks.preprocessing.NorrisWilliamsDerivative(Window=5, GapSize=3, Derivative=1)
                patworks.preprocessing.SIMCADerivative(Window=9, PaddingMode="crop")
            };
            for k = 1:numel(derivSteps)
                CoreRefactorParityTest.verifyTransformerContract( ...
                    testCase, derivSteps{k}, X, Xtest);
            end
        end

        function featureSelectionParityAndDeterminism(testCase)
            [X, Xtest, axis, y, Y2] = CoreRefactorParityTest.spectralData();
            meta = struct("XAxis", axis, "FeatureNames", "wl_" + string(1: numel(axis)));

            Xc = X - mean(X, 1);
            XtestC = Xtest - mean(X, 1);
            plsBase = patworks.regression.PLS(NumComponents=3).fit(Xc, y);

            % VIPSelector & SRSelector
            vip = patworks.featureSelection.VIPSelector(plsBase, Threshold=1.0);
            sr = patworks.featureSelection.SRSelector(plsBase, Threshold=0.25);
            for cellSel = {vip, sr}
                sel = cellSel{1};
                [Xs1, fitSel] = sel.fitTransform(Xc);
                fitSel2 = sel.fit(Xc);
                Xs2 = fitSel2.transform(Xc);
                testCase.verifyFalse(sel.IsFitted);
                testCase.verifyTrue(fitSel.IsFitted);
                CoreRefactorParityTest.assertClose(testCase, Xs1, Xs2, 0);
                mask = fitSel.getSupport();
                idx = fitSel.getSupport(Indices=true);
                testCase.verifyGreaterThan(numel(idx), 0);
                testCase.verifyEqual(find(mask), idx);
                testCase.verifyEqual(fitSel.transform(XtestC), XtestC(:, idx));
                Xinv = fitSel.inverseTransform(fitSel.transform(XtestC));
                testCase.verifyEqual(Xinv(:, idx), XtestC(:, idx));
                testCase.verifyEqual(Xinv(:, ~mask), ...
                    zeros(size(XtestC, 1), nnz(~mask)));
                metaOut = fitSel.transformMetadata(meta);
                testCase.verifyEqual(metaOut.XAxis, axis(idx));
            end

            % CARSSelector determinism & slicing
            carsProto = patworks.featureSelection.CARSSelector( ...
                NumIterations=20, StopIteration=10, NumComponents=3, Seed=2026);
            [XcarsA, carsA] = carsProto.fitTransform(X, y);
            carsB = carsProto.fit(X, y);
            testCase.verifyFalse(carsProto.IsFitted);
            testCase.verifyEqual(carsA.getSupport(Indices=true), ...
                carsB.getSupport(Indices=true));
            testCase.verifyEqual(XcarsA, X(:, carsA.getSupport()));
            testCase.verifyEqual(carsA.transform(Xtest), Xtest(:, carsA.getSupport()));

            % CovSelSelector on multivariate Y2
            covProto = patworks.featureSelection.CovSelSelector( ...
                TopK=6, ScaleResponses=true);
            [Xcov1, covFit] = covProto.fitTransform(X, Y2);
            covFit2 = covProto.fit(X, Y2);
            testCase.verifyFalse(covProto.IsFitted);
            testCase.verifyEqual(covFit.SelectionOrder, covFit2.SelectionOrder);
            testCase.verifyEqual(numel(covFit.SelectionOrder), 6);
            testCase.verifyEqual(sort(covFit.SelectionOrder), ...
                covFit.getSupport(Indices=true));
            testCase.verifyEqual(Xcov1, X(:, covFit.getSupport()));

            % SPASelector (SPA)
            spaProto = patworks.featureSelection.SPASelector( ...
                NumVariables=5, StartIndex=8);
            [Xspa1, spaFit] = spaProto.fitTransform(X);
            spaFit2 = spaProto.fit(X);
            testCase.verifyFalse(spaProto.IsFitted);
            testCase.verifyEqual(spaFit.ProjectionOrder(1), 8);
            testCase.verifyEqual(spaFit.ProjectionOrder, spaFit2.ProjectionOrder);
            testCase.verifyEqual(Xspa1, X(:, spaFit.getSupport()));

            % FoldPLSSelector & MCUVESelector & RangeSelector & IndexSelector
            foldSel = patworks.featureSelection.FoldPLSSelector( ...
                Method="vip", TopK=8);
            [Xfs, foldFit] = foldSel.fitTransform(X, y);
            testCase.verifyFalse(foldSel.IsFitted);
            testCase.verifyEqual(size(Xfs, 2), 8);
            testCase.verifyEqual(foldFit.transform(Xtest), ...
                Xtest(:, foldFit.getSupport()));

            uve = patworks.featureSelection.MCUVESelector( ...
                TopK=7, NumComponents=2, NumResamples=25, Seed=2026);
            uveA = uve.fit(X, y);
            uveB = uve.fit(X, y);
            testCase.verifyFalse(uve.IsFitted);
            testCase.verifyEqual(uveA.getSupport(Indices=true), ...
                uveB.getSupport(Indices=true));

            rc = patworks.preprocessing.RangeSelector( ...
                Start=axis(6), End=axis(20), Axis=axis);
            [Xrc, rcFit] = rc.fitTransform(X);
            testCase.verifyEqual(Xrc, rcFit.transform(X));

            ix = patworks.preprocessing.IndexSelector(Features=[3, 9, 15, 27]);
            [~, ixFit] = ix.fitTransform(X);
            testCase.verifyEqual(ixFit.transform(Xtest), Xtest(:, [3, 9, 15, 27]));
        end

        function projectionAndNonOrthogonalMetricContracts(testCase)
            [X, Xtest, ~, y] = CoreRefactorParityTest.spectralData();

            % PCA: full vs covariance_eigh vs randomized + whitening
            pcaFull = patworks.decomposition.PCA(NumComponents=4, Solver="full");
            [Tfull, fitFull] = pcaFull.fitTransform(X);
            fitCov = patworks.decomposition.PCA( ...
                NumComponents=4, Solver="covariance_eigh").fit(X);
            fitRand = patworks.decomposition.PCA( ...
                NumComponents=4, Solver="randomized", Seed=42).fit(X);
            testCase.verifyFalse(pcaFull.IsFitted);
            CoreRefactorParityTest.assertClose(testCase, Tfull, ...
                fitFull.transform(X), CoreRefactorParityTest.RelTol);
            CoreRefactorParityTest.assertClose(testCase, fitCov.Components, ...
                fitFull.Components, 1e-11);
            CoreRefactorParityTest.assertClose(testCase, ...
                fitRand.inverseTransform(fitRand.transform(Xtest)), ...
                fitFull.inverseTransform(fitFull.transform(Xtest)), 1e-8);

            pcaWhite = patworks.decomposition.PCA(NumComponents=4, Whiten=true).fit(X);
            Tw = pcaWhite.transform(Xtest);
            CoreRefactorParityTest.assertClose(testCase, ...
                pcaWhite.inverseTransform(Tw), ...
                fitFull.inverseTransform(fitFull.transform(Xtest)), 1e-12);

            % SparsePCA: deflation & als + ScoreCovariance / non-orthogonal T2 contract
            for alg = ["deflation", "als"]
                spProto = patworks.decomposition.SparsePCA( ...
                    NumComponents=3, L1Bound=3.0, Algorithm=alg, ...
                    MaxIterations=300, Tolerance=1e-8, NJobs=1);
                [Tsp, spFit] = spProto.fitTransform(X);
                testCase.verifyFalse(spProto.IsFitted);
                CoreRefactorParityTest.assertClose(testCase, Tsp, ...
                    spFit.transform(X), CoreRefactorParityTest.RelTol);
                testCase.verifyEqual(size(spFit.ScoreCovariance), [3, 3]);
                diagOut = spFit.diagnostics(Xtest);
                dT = diagOut.Scores - spFit.ScoreMean;
                expectedT2 = sum((dT / spFit.ScoreCovariance) .* dT, 2);
                CoreRefactorParityTest.assertClose(testCase, ...
                    diagOut.HotellingT2, expectedT2, 1e-11);
                ht2 = patworks.outliers.HotellingT2(spFit).fit(X);
                CoreRefactorParityTest.assertClose(testCase, ...
                    ht2.predictResiduals(Xtest), expectedT2, 1e-11);
            end

            % orthomax & RotatedPCA & RotatedPredictor invariance contracts
            [Arot, R] = patworks.decomposition.orthomax( ...
                fitFull.XLoadings, Method="varimax", Normalize=true);
            CoreRefactorParityTest.assertClose(testCase, R.' * R, eye(4), 1e-12);
            CoreRefactorParityTest.assertClose(testCase, Arot, ...
                fitFull.XLoadings * R, CoreRefactorParityTest.RelTol);

            rotPCA = patworks.decomposition.orthomax(fitFull, Method="varimax");
            testCase.verifyClass(rotPCA, "patworks.decomposition.RotatedPCA");
            % Subspace reconstruction & Mahalanobis T2 are basis-invariant under orthomax!
            CoreRefactorParityTest.assertClose(testCase, ...
                rotPCA.inverseTransform(rotPCA.transform(Xtest)), ...
                fitFull.inverseTransform(fitFull.transform(Xtest)), 1e-12);
            t2Orig = patworks.outliers.HotellingT2(fitFull).fit(X).predictResiduals(Xtest);
            t2Rot = patworks.outliers.HotellingT2(rotPCA).fit(X).predictResiduals(Xtest);
            CoreRefactorParityTest.assertClose(testCase, t2Rot, t2Orig, 1e-11);

            plsFit = patworks.regression.PLS(NumComponents=3).fit(X, y);
            rotPred = patworks.decomposition.orthomax(plsFit, Method="equamax");
            testCase.verifyClass(rotPred, "patworks.decomposition.RotatedPredictor");
            CoreRefactorParityTest.assertClose(testCase, ...
                rotPred.predict(Xtest), plsFit.predict(Xtest), ...
                CoreRefactorParityTest.RelTol);
            t2PLS = patworks.outliers.HotellingT2(plsFit).fit(X).predictResiduals(Xtest);
            t2RotPLS = patworks.outliers.HotellingT2(rotPred).fit(X).predictResiduals(Xtest);
            CoreRefactorParityTest.assertClose(testCase, t2RotPLS, t2PLS, 1e-11);

            % RobustPCA & OSC
            rpca = patworks.decomposition.RobustPCA( ...
                NumComponents=2, NumTrials=40, Seed=7);
            [Trp, rpcaFit] = rpca.fitTransform(X);
            testCase.verifyFalse(rpca.IsFitted);
            CoreRefactorParityTest.assertClose(testCase, Trp, ...
                rpcaFit.transform(X), CoreRefactorParityTest.RelTol);

            for oscMethod = ["wold", "sjoblom", "fearn"]
                osc = patworks.preprocessing.OSC( ...
                    NumComponents=1, Method=oscMethod);
                [Xosc1, oscFit] = osc.fitTransform(X, y);
                oscFit2 = osc.fit(X, y);
                testCase.verifyFalse(osc.IsFitted);
                testCase.verifyTrue(oscFit.IsFitted);
                CoreRefactorParityTest.assertClose(testCase, Xosc1, ...
                    oscFit2.transform(X), CoreRefactorParityTest.RelTol);
            end

            % TSNE (transductive) & UMAP (inductive out-of-sample transform)
            tsneProto = patworks.decomposition.TSNE( ...
                NumComponents=2, Perplexity=8, MaxIterations=120, ...
                ExaggerationIterations=40, Seed=11, NJobs=1);
            [Ytsne, tsneFit] = tsneProto.fitTransform(X);
            testCase.verifyFalse(tsneProto.IsFitted);
            testCase.verifySize(Ytsne, [size(X, 1), 2]);
            CoreRefactorParityTest.assertClose(testCase, Ytsne, ...
                tsneFit.transform(X), CoreRefactorParityTest.RelTol);
            testCase.verifyError(@() tsneFit.transform(Xtest), ...
                "patworks:decomposition:TransductiveEmbedding");

            umapProto = patworks.decomposition.UMAP( ...
                NumComponents=2, NumNeighbors=6, MaxIterations=50, ...
                TransformEpochs=25, Seed=11, NJobs=1);
            [Yumap, umapFit] = umapProto.fitTransform(X);
            umapFitB = umapProto.fit(X);
            testCase.verifyFalse(umapProto.IsFitted);
            testCase.verifySize(Yumap, [size(X, 1), 2]);
            CoreRefactorParityTest.assertClose(testCase, Yumap, ...
                umapFitB.Embedding, CoreRefactorParityTest.RelTol);
            YumapTestA = umapFit.transform(Xtest);
            YumapTestB = umapFit.transform(Xtest);
            testCase.verifySize(YumapTestA, [size(Xtest, 1), 2]);
            CoreRefactorParityTest.assertClose(testCase, YumapTestA, ...
                YumapTestB, CoreRefactorParityTest.RelTol);
        end

        function regressionSolversPrecisionAndSpecializedModels(testCase)
            [X, Xtest, ~, y, Y2] = CoreRefactorParityTest.spectralData();
            A = 4;

            % PLS1 (univariate): ikpls1, ikpls2, dspls, simpls & textbook NIPALS coincide!
            [bNipals1, yMean1, xMean1] = CoreRefactorParityTest.referenceNIPALS(X, y, A, true);
            yhatNipals1 = (Xtest - xMean1) * bNipals1 + yMean1;
            for alg = {"ikpls1", "ikpls2", "dspls", "simpls"}
                pls = patworks.regression.PLS( ...
                    NumComponents=A, Scale=true, Algorithm=alg{1});
                fitted = pls.fit(X, y);
                testCase.verifyFalse(pls.IsFitted);
                CoreRefactorParityTest.assertClose(testCase, ...
                    fitted.Coef.', bNipals1, 1e-12);
                CoreRefactorParityTest.assertClose(testCase, ...
                    fitted.predict(Xtest), yhatNipals1, 1e-12);

                % Component-path parity against individual fits
                pathPred = fitted.predictAllComponents(Xtest);
                testCase.verifySize(pathPred, [A, size(Xtest, 1), 1]);
                for a = 1:A
                    subFit = patworks.regression.PLS( ...
                        NumComponents=a, Scale=true, Algorithm=alg{1}).fit(X, y);
                    CoreRefactorParityTest.assertClose(testCase, ...
                        reshape(pathPred(a, :, :), size(Xtest, 1), 1), ...
                        subFit.predict(Xtest), CoreRefactorParityTest.RelTol);
                end
            end

            % PLS2 (multivariate): ikpls1, ikpls2, dspls & textbook NIPALS coincide;
            % simpls & dspls maintain orthonormal calibration scores (T'*T = I).
            [bNipals2, yMean2, xMean2] = CoreRefactorParityTest.referenceNIPALS(X, Y2, A, false);
            yhatNipals2 = (Xtest - xMean2) * bNipals2 + yMean2;
            for alg = {"ikpls1", "ikpls2", "dspls"}
                fitted2 = patworks.regression.PLS( ...
                    NumComponents=A, Scale=false, Algorithm=alg{1}).fit(X, Y2);
                CoreRefactorParityTest.assertClose(testCase, ...
                    fitted2.Coef.', bNipals2, 1e-11);
                CoreRefactorParityTest.assertClose(testCase, ...
                    fitted2.predict(Xtest), yhatNipals2, 1e-11);
            end
            simpls2 = patworks.regression.PLS( ...
                NumComponents=A, Scale=false, Algorithm="simpls").fit(X, Y2);
            dspls2 = patworks.regression.PLS( ...
                NumComponents=A, Scale=false, Algorithm="dspls").fit(X, Y2);
            CoreRefactorParityTest.assertClose(testCase, ...
                simpls2.XScores.' * simpls2.XScores, eye(A), 1e-12);
            CoreRefactorParityTest.assertClose(testCase, ...
                dspls2.XScores.' * dspls2.XScores, eye(A), 1e-12);
            pathPred2 = simpls2.predictAllComponents(Xtest);
            for a = 1:A
                subSimpls = patworks.regression.PLS( ...
                    NumComponents=a, Scale=false, Algorithm="simpls").fit(X, Y2);
                CoreRefactorParityTest.assertClose(testCase, ...
                    reshape(pathPred2(a, :, :), size(Xtest, 1), 2), ...
                    subSimpls.predict(Xtest), CoreRefactorParityTest.RelTol);
            end

            % Single vs Double precision contract
            plsSingle = patworks.regression.PLS( ...
                NumComponents=3, DType="single").fit(X, Y2);
            plsDouble = patworks.regression.PLS( ...
                NumComponents=3, DType="double").fit(X, Y2);
            yhatSingle = plsSingle.predict(Xtest);
            testCase.verifyClass(plsSingle.Coef, "single");
            testCase.verifyClass(yhatSingle, "single");
            CoreRefactorParityTest.assertClose(testCase, ...
                double(yhatSingle), plsDouble.predict(Xtest), 5e-5);

            % HuberPLS & RobustPLS
            huber = patworks.regression.HuberPLS(NumComponents=3, Scale=true);
            yOut = y;
            yOut(1) = yOut(1) + 15;
            huberFit = huber.fit(X, yOut);
            testCase.verifyFalse(huber.IsFitted);
            testCase.verifyLessThan(huberFit.TrainingWeights(1), 0.3);
            testCase.verifySize(huberFit.predict(Xtest), [size(Xtest, 1), 1]);

            rpls = patworks.regression.RobustPLS( ...
                NumComponents=2, NumTrials=40, Seed=5);
            rplsFit = rpls.fit(X, yOut);
            testCase.verifyFalse(rpls.IsFitted);
            testCase.verifySize(rplsFit.predict(Xtest), [size(Xtest, 1), 1]);

            % DomainInvariantPLS
            Xtarget = Xtest + 0.15 + 0.02 * randn(size(Xtest));
            dipals = patworks.regression.DomainInvariantPLS( ...
                NumComponents=3, Regularization=10, ...
                Preprocessing=patworks.preprocessing.SNV());
            dipalsFit = dipals.fit(X, y, Xtarget);
            testCase.verifyFalse(dipals.IsFitted);
            yTgt = dipalsFit.predict(Xtarget, Domain="target");
            ySrc = dipalsFit.predict(X, Domain="source");
            testCase.verifySize(yTgt, [size(Xtarget, 1), 1]);
            testCase.verifySize(ySrc, [size(X, 1), 1]);

            % MLR, PCR, Ridge-regularized SBC & ConsistencyRegressor
            mlr = patworks.regression.MLR(FitIntercept=true, Scale=false, NJobs=1);
            mlrFit = mlr.fit(X(:, 1:8), Y2);
            testCase.verifyFalse(mlr.IsFitted);
            Xc8 = X(:, 1:8) - mean(X(:, 1:8), 1);
            Yc2 = Y2 - mean(Y2, 1);
            bOLS = Xc8 \ Yc2;
            CoreRefactorParityTest.assertClose(testCase, mlrFit.predict(Xtest(:, 1:8)), ...
                (Xtest(:, 1:8) - mean(X(:, 1:8), 1)) * bOLS + mean(Y2, 1), 1e-12);

            pcr = patworks.regression.PCR( ...
                NumComponents=4, FitIntercept=true, Scale=true, NJobs=1);
            [Tpcr, pcrFit] = pcr.fitTransform(X, Y2);
            testCase.verifyFalse(pcr.IsFitted);
            CoreRefactorParityTest.assertClose(testCase, Tpcr, ...
                pcrFit.transform(X), CoreRefactorParityTest.RelTol);
            testCase.verifySize(pcrFit.predict(Xtest), [size(Xtest, 1), 2]);

            analyteSpec = exp(-((1:size(X, 2)) - 20).^2 / 18);
            Xnoise = 0.02 * randn(30, size(X, 2));
            sbc = patworks.regression.SBC( ...
                AnalyteSpectrum=analyteSpec, Regularization=1e-2, NJobs=1);
            sbcFit = sbc.fit(Xnoise);
            testCase.verifyFalse(sbc.IsFitted);
            CoreRefactorParityTest.assertClose(testCase, sbcFit.UnitResponse, 1, 1e-13);

            ySemi = y;
            ySemi(1:3:end) = NaN;
            consReg = patworks.regression.ConsistencyRegressor( ...
                Regularization=1e-3, ConsistencyWeight=0.5, Method="paired");
            consFit = consReg.fitPaired(X, X + 0.01 * randn(size(X)), ySemi);
            testCase.verifyFalse(consReg.IsFitted);
            testCase.verifySize(consFit.predict(Xtest), [size(Xtest, 1), 1]);

            % CLS & bayesianCLS
            pureS = [exp(-((1:size(X, 2)) - 14).^2 / 25); ...
                     exp(-((1:size(X, 2)) - 34).^2 / 25)];
            Ctrue = [0.3, 0.7; 0.65, 0.35; 0.85, 0.15; 0.15, 0.85];
            Xmix = Ctrue * pureS + 1e-3 * randn(4, size(X, 2));
            clsFit = patworks.regression.CLS( ...
                Algorithm="iot", PureSpectra=pureS, NJobs=1).fit(Xmix);
            Cpred = clsFit.predict(Xmix);
            CoreRefactorParityTest.assertClose(testCase, sum(Cpred, 2), ...
                ones(4, 1), 1e-12);
            CoreRefactorParityTest.assertClose(testCase, Cpred, Ctrue, 2e-2);

            bclsA = patworks.regression.bayesianCLS(Xmix, pureS, ...
                Constraint="simplex", BaselineOrder=0, NumDraws=80, ...
                NumWarmup=40, NumChains=2, Seed=20261202, NJobs=1);
            bclsB = patworks.regression.bayesianCLS(Xmix, pureS, ...
                Constraint="simplex", BaselineOrder=0, NumDraws=80, ...
                NumWarmup=40, NumChains=2, Seed=20261202, NJobs=1);
            CoreRefactorParityTest.assertClose(testCase, ...
                bclsA.PosteriorMean, bclsB.PosteriorMean, 0);
            CoreRefactorParityTest.assertClose(testCase, ...
                sum(bclsA.PosteriorMean, 2), ones(4, 1), 1e-12);
            CoreRefactorParityTest.assertClose(testCase, ...
                bclsA.PosteriorMean, Ctrue, 3e-2);
        end

        function classificationParityBinaryAndMulticlass(testCase)
            [X, Xtest, labels3, labels2] = CoreRefactorParityTest.classificationData();

            % PLSDA: binary & multiclass
            for cellLbl = {labels2, labels3}
                lbl = cellLbl{1};
                nClasses = numel(unique(lbl));
                plsda = patworks.classification.PLSDA(NumComponents=3, Scale=true);
                [Tda, daFit] = plsda.fitTransform(X, lbl);
                testCase.verifyFalse(plsda.IsFitted);
                CoreRefactorParityTest.assertClose(testCase, Tda, ...
                    daFit.transform(X), CoreRefactorParityTest.RelTol);
                pred = daFit.predict(Xtest);
                proba = daFit.predictProba(Xtest);
                dec = daFit.decisionFunction(Xtest);
                [pathLbl, pathProba] = daFit.predictClassPath(Xtest);
                testCase.verifySize(pred, [size(Xtest, 1), 1]);
                testCase.verifySize(proba, [size(Xtest, 1), nClasses]);
                CoreRefactorParityTest.assertClose(testCase, ...
                    sum(proba, 2), ones(size(Xtest, 1), 1), 1e-13);
                testCase.verifyEqual(pathLbl(:, end), pred);
                CoreRefactorParityTest.assertClose(testCase, ...
                    pathProba(:, :, end), proba, CoreRefactorParityTest.RelTol);
                testCase.verifyGreaterThan(daFit.score(X, lbl), 0.9);
                testCase.verifyEqual(size(dec, 1), size(Xtest, 1));
            end

            % SIMCA: strict & mostprobable
            simcaStrict = patworks.classification.SIMCA( ...
                NumComponents=2, Scale=true, PredictionRule="strict", NJobs=1);
            simFitS = simcaStrict.fit(X, labels3);
            testCase.verifyFalse(simcaStrict.IsFitted);
            [predStrict, diagSim] = simFitS.predict(Xtest);
            testCase.verifyClass(predStrict, "string");
            testCase.verifySize(diagSim.QResiduals, [size(Xtest, 1), 3]);
            testCase.verifySize(diagSim.HotellingT2, [size(Xtest, 1), 3]);

            simFitMP = patworks.classification.SIMCA( ...
                NumComponents=2, Scale=true, PredictionRule="mostprobable", ...
                NJobs=1).fit(X, labels3);
            predMP = simFitMP.predict(X);
            testCase.verifyGreaterThan(mean(predMP == labels3), 0.9);

            % SVMDA: linear & rbf, binary & multiclass
            for kernel = ["linear", "rbf"]
                for cellLbl = {labels2, labels3}
                    lbl = cellLbl{1};
                    svm = patworks.classification.SVMDA( ...
                        Kernel=kernel, BoxConstraint=2, KernelScale=4, NJobs=1);
                    svmFit = svm.fit(X, lbl);
                    testCase.verifyFalse(svm.IsFitted);
                    [predSvm, scoresSvm] = svmFit.predict(Xtest);
                    CoreRefactorParityTest.assertClose(testCase, scoresSvm, ...
                        svmFit.decisionFunction(Xtest), CoreRefactorParityTest.RelTol);
                    testCase.verifySize(predSvm, [size(Xtest, 1), 1]);
                    testCase.verifyGreaterThan(svmFit.score(X, lbl), 0.9);
                end
            end
        end

        function outliersQResidualsHotellingT2AndCooksDistance(testCase)
            [X, Xtest, ~, y] = CoreRefactorParityTest.spectralData();

            % PCA Q-residuals & Hotelling's T^2 exact algebraic parity
            pcaFit = patworks.decomposition.PCA(NumComponents=3).fit(X);
            for method = ["jackson-mudholkar", "chi-square", "percentile"]
                qProto = patworks.outliers.QResiduals( ...
                    pcaFit, Confidence=0.95, Method=method);
                [qCal, qFit] = qProto.fitPredictResiduals(X);
                testCase.verifyFalse(qProto.IsFitted);
                testCase.verifyGreaterThan(qFit.CriticalValue, 0);
                XhatTest = pcaFit.inverseTransform(pcaFit.transform(Xtest));
                expectedQ = sum((Xtest - XhatTest).^2, 2);
                CoreRefactorParityTest.assertClose(testCase, ...
                    qFit.predictResiduals(Xtest), expectedQ, 1e-12);
                CoreRefactorParityTest.assertClose(testCase, ...
                    qFit.scoreSamples(X), qCal, CoreRefactorParityTest.RelTol);
            end

            t2Proto = patworks.outliers.HotellingT2(pcaFit, Confidence=0.95);
            [~, t2Fit] = t2Proto.fitPredictResiduals(X);
            testCase.verifyFalse(t2Proto.IsFitted);
            scoresTest = pcaFit.transformLatent(Xtest);
            expectedT2 = sum(scoresTest.^2 ./ pcaFit.ExplainedVariance(:).', 2);
            CoreRefactorParityTest.assertClose(testCase, ...
                t2Fit.predictResiduals(Xtest), expectedT2, 1e-12);

            % PLS + Pipeline: Q, T^2, Leverage, Studentized, Cook's Distance
            pipe = patworks.Pipeline({ ...
                patworks.preprocessing.SNV(), ...
                patworks.regression.PLS(NumComponents=3, Scale=true) ...
            }).fit(X, y);

            qPipe = patworks.outliers.QResiduals(pipe).fit(X);
            t2Pipe = patworks.outliers.HotellingT2(pipe).fit(X);
            Xextreme = Xtest(1, :);
            Xextreme(22) = Xextreme(22) + 25;
            testCase.verifyEqual(qPipe.predict(Xextreme), -1);
            t2Vals = t2Pipe.predictResiduals(Xtest);
            plsStep = pipe.Steps{end};
            Xprep = pipe.Steps{1}.transform(Xtest);
            Tprep = plsStep.transform(Xprep);
            expectedPLST2 = sum(Tprep.^2 ./ var(plsStep.XScores, 1, 1), 2);
            CoreRefactorParityTest.assertClose(testCase, t2Vals, expectedPLST2, 1e-12);

            % Cook's Distance (conditional & refit) on PLS and Pipeline
            plsDirect = patworks.regression.PLS( ...
                NumComponents=2, Scale=false).fit(X, y);
            for method = ["conditional", "refit"]
                cookProto = patworks.outliers.CooksDistance( ...
                    plsDirect, Method=method, NJobs=1);
                [cookVals, cookFit] = cookProto.fitPredictResiduals(X, y);
                testCase.verifyFalse(cookProto.IsFitted);
                CoreRefactorParityTest.assertClose(testCase, ...
                    cookFit.CriticalValue, 4 / size(X, 1), CoreRefactorParityTest.RelTol);
                CoreRefactorParityTest.assertClose(testCase, ...
                    cookFit.predictResiduals(X, y), cookVals, CoreRefactorParityTest.RelTol);
                labels = cookFit.predict(X, y);
                testCase.verifyTrue(all(ismember(labels, [-1, 1])));
            end

            cookPipe = patworks.outliers.CooksDistance( ...
                pipe, Method="conditional", NJobs=1).fit(X, y);
            testCase.verifySize(cookPipe.predictResiduals(X, y), [size(X, 1), 1]);

            % DModX, Leverage & StudentizedResiduals contracts
            dmodProto = patworks.outliers.DModX(pcaFit, Confidence=0.95);
            [dmodVals, dmodFit] = dmodProto.fitPredictResiduals(X);
            testCase.verifyFalse(dmodProto.IsFitted);
            testCase.verifyGreaterThan(dmodFit.CriticalValue, 0);
            CoreRefactorParityTest.assertClose(testCase, ...
                dmodFit.predictResiduals(X, Workset=true), dmodVals, CoreRefactorParityTest.RelTol);

            levProto = patworks.outliers.Leverage(plsDirect, Confidence=0.95);
            [levVals, levFit] = levProto.fitPredictResiduals(X);
            testCase.verifyFalse(levProto.IsFitted);
            CoreRefactorParityTest.assertClose(testCase, ...
                sum(levVals), plsDirect.NumComponents, 1e-12);
            CoreRefactorParityTest.assertClose(testCase, ...
                levFit.predictResiduals(X), levVals, CoreRefactorParityTest.RelTol);

            studProto = patworks.outliers.StudentizedResiduals(plsDirect, Confidence=0.95);
            [studVals, studFit] = studProto.fitPredictResiduals(X, y);
            testCase.verifyFalse(studProto.IsFitted);
            CoreRefactorParityTest.assertClose(testCase, ...
                studFit.predictResiduals(X, y, Workset=true), studVals, CoreRefactorParityTest.RelTol);
        end

        function modelSelectionLeakageIsolationAndReproducibility(testCase)
            [X, ~, axis, y] = CoreRefactorParityTest.spectralData();
            n = size(X, 1);
            groups = repelem((1:6).', 6);
            strata = repmat([1; 2; 3], 12, 1);

            % makeSplits determinism & strict group isolation
            spA = patworks.modelSelection.makeSplits( ...
                n, Method="group", NumFolds=3, Groups=groups, Seed=99);
            spB = patworks.modelSelection.makeSplits( ...
                n, Method="group", NumFolds=3, Groups=groups, Seed=99);
            testCase.verifyEqual(spA, spB);
            for f = 1:numel(spA)
                trainGroups = unique(groups(spA(f).TrainIndices));
                testGroups = unique(groups(spA(f).TestIndices));
                testCase.verifyEmpty(intersect(trainGroups, testGroups));
            end

            spStrat = patworks.modelSelection.makeSplits( ...
                n, Method="stratified", NumFolds=4, Labels=strata, Seed=99);
            testCase.verifyEqual(numel(spStrat), 4);
            spTime = patworks.modelSelection.makeSplits( ...
                n, Method="time", NumFolds=3, Gap=2);
            for f = 1:numel(spTime)
                testCase.verifyLessThan( ...
                    max(spTime(f).TrainIndices) + 2, min(spTime(f).TestIndices));
            end

            % crossValidate: exact fold-local isolation parity vs manual loop
            pipeTemplate = patworks.Pipeline({ ...
                patworks.preprocessing.MSC(), ...
                patworks.preprocessing.StandardScaler(), ...
                patworks.regression.PLS(NumComponents=3, Scale=false) ...
            });
            cvRes = patworks.modelSelection.crossValidate( ...
                pipeTemplate, X, y, Splits=spA, Scoring="rmse", ...
                Aggregation="pooled", ReturnModels=true, NJobs=1, Seed=77);
            testCase.verifyFalse(pipeTemplate.IsFitted);

            manualOOF = zeros(n, 1);
            for f = 1:numel(spA)
                tr = spA(f).TrainIndices;
                te = spA(f).TestIndices;
                foldFit = pipeTemplate.fit(X(tr, :), y(tr));
                manualOOF(te) = foldFit.predict(X(te, :));
            end
            CoreRefactorParityTest.assertClose(testCase, ...
                cvRes.OutOfFoldPredictions, manualOOF, CoreRefactorParityTest.RelTol);
            CoreRefactorParityTest.assertClose(testCase, ...
                cvRes.Score, sqrt(mean((y - manualOOF).^2)), CoreRefactorParityTest.RelTol);

            % Component selection via plsPathSearch (with ScoreTolerance) & selectComponents
            candidates = [struct("Order", 1); struct("Order", 2)];
            factory = @(s) patworks.preprocessing.SavGol( ...
                Window=7, PolyOrder=s.Order, Derivative=1);
            pathRes = patworks.modelSelection.plsPathSearch( ...
                factory, candidates, 1:5, X, y, Splits=spA, ...
                Scoring="rmse", ScoreTolerance=0.05, NJobs=1);
            testCase.verifyTrue(pathRes.BestEstimator.IsFitted);
            testCase.verifyLessThanOrEqual( ...
                pathRes.BestParameters.NumComponents, ...
                pathRes.Results.NumComponents(pathRes.OptimalIndex));

            selCols = patworks.inspector.internal.selectComponents( ...
                eye(5, 4), [2, 4]);
            testCase.verifyEqual(selCols, [0, 0; 1, 0; 0, 0; 0, 1; 0, 0]);

            % intervalPLSSearch & multiIntervalPLSSearch deterministic parity
            metaAxis = struct("XAxis", axis, "XAxisUnits", "nm");
            iPLS = patworks.modelSelection.intervalPLSSearch( ...
                X, y, Width=12, Step=12, Components=1:3, Splits=spA, ...
                Metadata=metaAxis, NJobs=1);
            testCase.verifyTrue(iPLS.BestEstimator.IsFitted);
            testCase.verifyEqual(find(iPLS.SupportMask).', iPLS.SelectedIndices);

            miA = patworks.modelSelection.multiIntervalPLSSearch( ...
                X, y, Width=16, Components=1:3, Strategy="forward", ...
                MaxIntervals=2, Splits=spA, NJobs=1, Seed=1234);
            miB = patworks.modelSelection.multiIntervalPLSSearch( ...
                X, y, Width=16, Components=1:3, Strategy="forward", ...
                MaxIntervals=2, Splits=spA, NJobs=1, Seed=1234);
            testCase.verifyEqual(miA.SelectedIndices, miB.SelectedIndices);
            CoreRefactorParityTest.assertClose(testCase, ...
                miA.BestScore, miB.BestScore, CoreRefactorParityTest.RelTol);
        end

        function multiwayParafacTuckerNplsAndMlpcaParity(testCase)
            % Construct noisy low-rank 3-way tensor (J=7, K=8, I=18 samples in mode 3)
            I = 18;
            J = 7;
            K = 8;
            R = 2;
            Btrue = [sin(linspace(0.2, 2.5, J)).', cos(linspace(0.1, 2.0, J)).'];
            Ctrue = [exp(-((1:K).' - 3).^2 / 5), exp(-((1:K).' - 6).^2 / 5)];
            Atrue = randn(I, R);
            Atest = randn(6, R);
            Xclean = zeros(J, K, I);
            XcleanTest = zeros(J, K, 6);
            for r = 1:R
                Xclean = Xclean + reshape(Btrue(:, r) * Ctrue(:, r).', J, K, 1) .* ...
                    reshape(Atrue(:, r), 1, 1, I);
                XcleanTest = XcleanTest + reshape(Btrue(:, r) * Ctrue(:, r).', J, K, 1) .* ...
                    reshape(Atest(:, r), 1, 1, 6);
            end
            X = Xclean + 1e-4 * randn(size(Xclean));
            Xtest = XcleanTest + 1e-4 * randn(size(XcleanTest));
            y = 2.0 * Atrue(:, 1) - 1.5 * Atrue(:, 2) + 3.0 + 1e-3 * randn(I, 1);
            ytest = 2.0 * Atest(:, 1) - 1.5 * Atest(:, 2) + 3.0;

            % PARAFAC
            cpProto = patworks.multiway.PARAFAC( ...
                NumComponents=R, SampleMode=3, Center=true, ...
                Initialization="svd", MaxIterations=200, Tolerance=1e-9);
            cpFit = cpProto.fit(X);
            testCase.verifyFalse(cpProto.IsFitted);
            testCase.verifyTrue(cpFit.IsFitted);
            testCase.verifyTrue(all(diff(cpFit.ObjectiveHistory) <= 1e-9));
            CoreRefactorParityTest.assertClose(testCase, ...
                cpFit.reconstruct(), Xclean, 5e-3);
            TcpTest = cpFit.transform(Xtest);
            CoreRefactorParityTest.assertClose(testCase, ...
                cpFit.inverseTransform(TcpTest), cpFit.reconstruct(Xtest), ...
                CoreRefactorParityTest.RelTol);
            CoreRefactorParityTest.assertClose(testCase, ...
                cpFit.reconstruct(Xtest), XcleanTest, 5e-3);

            % Tucker (HOSVD & HOOI)
            for alg = ["hosvd", "hooi"]
                tkProto = patworks.multiway.Tucker( ...
                    Ranks=[2, 2, 2], SampleMode=3, Center=true, Algorithm=alg);
                tkFit = tkProto.fit(X);
                testCase.verifyFalse(tkProto.IsFitted);
                CoreRefactorParityTest.assertClose(testCase, ...
                    tkFit.reconstruct(), Xclean, 5e-3);
                CoreRefactorParityTest.assertClose(testCase, ...
                    tkFit.inverseTransform(tkFit.transform(Xtest)), ...
                    tkFit.reconstruct(Xtest), CoreRefactorParityTest.RelTol);
            end

            % NPLS: 3-way tensor vs unfolded FeatureShape=[J, K] matrix equivalence
            nplsTensor = patworks.multiway.NPLS( ...
                NumComponents=R, SampleMode=3, Center=true);
            nplsFitT = nplsTensor.fit(X, y);
            testCase.verifyFalse(nplsTensor.IsFitted);
            yhatT = nplsFitT.predict(Xtest);
            CoreRefactorParityTest.assertClose(testCase, yhatT, ytest, 2e-2);
            testCase.verifySize(nplsFitT.reconstruct(), size(X));

            Xmat = reshape(permute(X, [3, 1, 2]), I, J * K);
            XmatTest = reshape(permute(Xtest, [3, 1, 2]), 6, J * K);
            nplsFitM = patworks.multiway.NPLS( ...
                NumComponents=R, SampleMode=3, FeatureShape=[J, K], ...
                Center=true).fit(Xmat, y);
            CoreRefactorParityTest.assertClose(testCase, ...
                nplsFitM.predict(XmatTest), yhatT, CoreRefactorParityTest.RelTol);

            % MLPCA: uniform uncertainties match uncentered SVD; heterogeneous converge
            U0 = randn(20, 2);
            V0 = orth(randn(10, 2));
            Xml = U0 * V0.' + 1e-3 * randn(20, 10);
            Suni = 0.05 * ones(size(Xml));
            mlProto = patworks.multiway.MLPCA( ...
                NumComponents=2, MaxIterations=200, Tolerance=1e-10, NJobs=1);
            mlUni = mlProto.fit(Xml, StandardDeviations=Suni);
            testCase.verifyFalse(mlProto.IsFitted);
            [Usvd, Ssvd, Vsvd] = svd(Xml, "econ");
            Xsvd2 = Usvd(:, 1:2) * Ssvd(1:2, 1:2) * Vsvd(:, 1:2).';
            CoreRefactorParityTest.assertClose(testCase, ...
                mlUni.reconstruct(), Xsvd2, 1e-11);

            Shet = 0.01 + 0.08 * rand(size(Xml));
            [Tml, mlHet] = mlProto.fitTransform(Xml, StandardDeviations=Shet);
            testCase.verifyTrue(mlHet.IsFitted);
            testCase.verifyTrue(all(diff(mlHet.ObjectiveHistory) <= 1e-10));
            CoreRefactorParityTest.assertClose(testCase, ...
                mlHet.transform(Xml, StandardDeviations=Shet), Tml, 1e-11);
        end

        function pipelineAndCompositionEndToEndParity(testCase)
            [X, Xtest, ~, y] = CoreRefactorParityTest.spectralData();
            [~, ~, labels3] = CoreRefactorParityTest.classificationData();

            % Regression Pipeline: MSC + SavGol derivative + StandardScaler + PLS
            s1 = patworks.preprocessing.MSC();
            s2 = patworks.preprocessing.SavGol(Window=7, PolyOrder=2, Derivative=1);
            s3 = patworks.preprocessing.StandardScaler();
            s4 = patworks.regression.PLS(NumComponents=3, Scale=false);

            regPipe = patworks.Pipeline({s1, s2, s3, s4});
            fittedReg = regPipe.fit(X, y);

            % Prototype & supplied step immutability
            testCase.verifyFalse(regPipe.IsFitted);
            testCase.verifyFalse(regPipe.Steps{1}.IsFitted);
            testCase.verifyFalse(regPipe.Steps{4}.IsFitted);
            testCase.verifyTrue(fittedReg.IsFitted);

            % Manual step-by-step exact equivalence (<= 1e-13)
            [Z1, f1] = s1.fitTransform(X);
            [Z2, f2] = s2.fitTransform(Z1);
            [Z3, f3] = s3.fitTransform(Z2);
            f4 = s4.fit(Z3, y);
            ZtestManual = f3.transform(f2.transform(f1.transform(Xtest)));
            yhatManual = f4.predict(ZtestManual);

            [Zthrough, ~, stages] = fittedReg.transformThrough(Xtest, 3);
            testCase.verifyEqual(height(stages), 3);
            CoreRefactorParityTest.assertClose(testCase, Zthrough, ...
                ZtestManual, CoreRefactorParityTest.RelTol);
            CoreRefactorParityTest.assertClose(testCase, ...
                fittedReg.predict(Xtest), yhatManual, CoreRefactorParityTest.RelTol);

            assembled = patworks.Pipeline.fromFittedSteps({f1, f2, f3, f4});
            CoreRefactorParityTest.assertClose(testCase, ...
                assembled.predict(Xtest), yhatManual, CoreRefactorParityTest.RelTol);

            % Classification Pipeline: SNV + SavGol + StandardScaler + PLSDA
            [Xc, XcTest] = CoreRefactorParityTest.classificationData();
            clsPipe = patworks.Pipeline({ ...
                patworks.preprocessing.SNV(), ...
                patworks.preprocessing.SavGol(Window=5, PolyOrder=2, Derivative=1), ...
                patworks.preprocessing.StandardScaler(), ...
                patworks.classification.PLSDA(NumComponents=3, Scale=false) ...
            });
            fittedCls = clsPipe.fit(Xc, labels3);
            testCase.verifyFalse(clsPipe.IsFitted);
            predCls = fittedCls.predict(XcTest);
            testCase.verifySize(predCls, [size(XcTest, 1), 1]);
            testCase.verifyGreaterThan(fittedCls.score(Xc, labels3), 0.9);

            % ColumnTransformer & FeatureUnion inside Pipeline
            ct = patworks.compose.ColumnTransformer({ ...
                "low", patworks.preprocessing.SNV(), 1:24; ...
                "high", patworks.preprocessing.SavGol(Window=5, PolyOrder=2, Derivative=1), 25:48 ...
            });
            fu = patworks.compose.FeatureUnion({ ...
                "snv", patworks.preprocessing.SNV(); ...
                "sg1", patworks.preprocessing.SavGol(Window=5, PolyOrder=2, Derivative=1) ...
            });
            for compCell = {ct, fu}
                comp = compCell{1};
                [Zc1, fitComp] = comp.fitTransform(X);
                fitComp2 = comp.fit(X);
                testCase.verifyFalse(comp.IsFitted);
                testCase.verifyTrue(fitComp.IsFitted);
                CoreRefactorParityTest.assertClose(testCase, Zc1, ...
                    fitComp2.transform(X), CoreRefactorParityTest.RelTol);
            end
        end
    end

    methods (Static, Access = private)
        function verifyTransformerContract(testCase, proto, X, Xtest)
            [Xt1, fitted1] = proto.fitTransform(X);
            fitted2 = proto.fit(X);
            Xt2 = fitted2.transform(X);
            testCase.verifyFalse(proto.IsFitted, ...
                "Unfitted prototype mutated for " + class(proto));
            testCase.verifyTrue(fitted1.IsFitted);
            testCase.verifyTrue(fitted2.IsFitted);
            CoreRefactorParityTest.assertClose(testCase, Xt1, Xt2, ...
                CoreRefactorParityTest.RelTol);
            Ytest1 = fitted1.transform(Xtest);
            Ytest2 = fitted2.transform(Xtest);
            CoreRefactorParityTest.assertClose(testCase, Ytest1, Ytest2, ...
                CoreRefactorParityTest.RelTol);
            testCase.verifyEqual(size(Ytest1, 1), size(Xtest, 1));
            testCase.verifyEqual(size(Ytest1, 2), fitted1.NumFeaturesOut);
        end

        function assertClose(testCase, actual, expected, relTol)
            testCase.verifySize(actual, size(expected));
            if isempty(expected)
                return
            end
            scale = max(1, max(abs(double(expected)), [], "all"));
            maxDiff = max(abs(double(actual) - double(expected)), [], "all");
            testCase.verifyLessThanOrEqual(maxDiff, relTol * scale);
        end

        function [X, Xtest, axis, y, Y2] = spectralData()
            nCal = 36;
            nTest = 12;
            p = 48;
            axis = linspace(1100, 2300, p);
            grid = linspace(0, 1, p);
            p1 = exp(-((grid - 0.28) / 0.08).^2);
            p2 = exp(-((grid - 0.62) / 0.10).^2);
            p3 = exp(-((grid - 0.82) / 0.07).^2);

            C = 0.2 + 1.6 * rand(nCal + nTest, 3);
            scatterGain = 0.85 + 0.30 * rand(nCal + nTest, 1);
            baseline = (0.05 + 0.10 * rand(nCal + nTest, 1)) + ...
                (0.04 * randn(nCal + nTest, 1)) .* (grid - 0.5);
            Xall = scatterGain .* (C * [p1; p2; p3]) + baseline + ...
                0.003 * randn(nCal + nTest, p) + 1.0;

            yAll = 2.5 * C(:, 1) - 1.2 * C(:, 2) + 0.5 + ...
                0.01 * randn(nCal + nTest, 1);
            y2All = [yAll, -0.8 * C(:, 1) + 1.9 * C(:, 3) + 1.0 + ...
                0.01 * randn(nCal + nTest, 1)];

            X = Xall(1:nCal, :);
            Xtest = Xall(nCal+1:end, :);
            y = yAll(1:nCal);
            Y2 = y2All(1:nCal, :);
        end

        function [X, Xtest, labels3, labels2] = classificationData()
            p = 32;
            grid = linspace(-1, 1, p);
            protoA = 1.0 + 0.8 * exp(-((grid + 0.45) / 0.20).^2);
            protoB = 1.0 + 0.8 * exp(-(grid / 0.20).^2);
            protoC = 1.0 + 0.8 * exp(-((grid - 0.45) / 0.20).^2);

            X = [protoA + 0.04 * randn(12, p); ...
                 protoB + 0.04 * randn(12, p); ...
                 protoC + 0.04 * randn(12, p)];
            labels3 = [repmat("ClassA", 12, 1); ...
                       repmat("ClassB", 12, 1); ...
                       repmat("ClassC", 12, 1)];
            labels2 = [repmat("Pos", 12, 1); repmat("Neg", 24, 1)];

            Xtest = [protoA + 0.04 * randn(4, p); ...
                     protoB + 0.04 * randn(4, p); ...
                     protoC + 0.04 * randn(4, p)];
        end

        function [B, yMean, xMean] = referenceNIPALS(X, Y, A, doScale)
            % Textbook deflating NIPALS reference for PLS1 & PLS2 parity checks
            xMean = mean(X, 1);
            yMean = mean(Y, 1);
            xStd = ones(1, size(X, 2));
            yStd = ones(1, size(Y, 2));
            if doScale
                xStd = std(X, 0, 1);
                yStd = std(Y, 0, 1);
                xStd(xStd == 0) = 1;
                yStd(yStd == 0) = 1;
            end
            E = (X - xMean) ./ xStd;
            F = (Y - yMean) ./ yStd;
            p = size(E, 2);
            q = size(F, 2);
            W = zeros(p, A);
            P = zeros(p, A);
            Q = zeros(q, A);
            for a = 1:A
                if q == 1
                    w = E.' * F;
                    w = w / norm(w);
                    t = E * w;
                    tt = t.' * t;
                    pVec = (E.' * t) / tt;
                    qVec = (F.' * t) / tt;
                else
                    S = E.' * F;
                    [vecs, vals] = eig(S.' * S, "vector");
                    [~, idx] = max(vals);
                    u = F * vecs(:, idx);
                    w = E.' * u;
                    w = w / norm(w);
                    t = E * w;
                    tt = t.' * t;
                    pVec = (E.' * t) / tt;
                    qVec = (F.' * t) / tt;
                end
                W(:, a) = w;
                P(:, a) = pVec;
                Q(:, a) = qVec;
                E = E - t * pVec.';
                F = F - t * qVec.';
            end
            R = W / (P.' * W);
            Bscaled = R * Q.';
            B = (Bscaled ./ xStd.') .* yStd;
        end
    end
end
