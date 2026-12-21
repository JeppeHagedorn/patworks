classdef NativeRobustModelsTest < matlab.unittest.TestCase
    methods (TestClassSetup)
        function project(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test)
        function pcaFullCoverageMatchesIndependentClassicalSubspace(testCase)
            a=(0:63)'*2*pi/64;X=[2*cos(a),sin(a),.2*cos(2*a)]+[3 -5 2];
            fitted=fit(patworks.decomposition.RobustPCA(NumComponents=2,Alpha=1),X);
            [~,S,V]=svd(X-mean(X,1),'econ');P=V(:,1:2);
            testCase.verifyEqual(fitted.XLoadings*fitted.XLoadings',P*P',AbsTol=1e-10);
            testCase.verifyEqual(fitted.ExplainedVariance,diag(S(1:2,1:2)).^2/63,AbsTol=1e-10);
            testCase.verifyEqual(fitted.Mean,mean(X,1),AbsTol=1e-10);
        end
        function pcaResistsOrthogonalContamination(testCase)
            [Xclean,X,truth]=contaminatedPredictors();
            robust=fit(patworks.decomposition.RobustPCA(NumComponents=2),X);
            [~,~,V]=svd(X-mean(X,1),'econ');
            robustError=norm(robust.XLoadings*robust.XLoadings'-truth*truth','fro');
            classicalError=norm(V(:,1:2)*V(:,1:2)'-truth*truth','fro');
            testCase.verifyLessThan(robustError,.25*classicalError);
            testCase.verifyLessThan(norm(robust.Mean-mean(Xclean,1)),1);
            testCase.verifyLessThanOrEqual(nnz(robust.InlierMask(81:end)),2);
        end
    end

    methods (Test, TestTags = {'Stochastic'})
        function pcaHighDimensionalGeometryAndPrediction(testCase)
            stream=RandStream('mt19937ar','Seed',testSupport.seed(111));
            X=randn(stream,48,3)*randn(stream,3,90)+.02*randn(stream,48,90);
            template=patworks.decomposition.RobustPCA(NumComponents=3,Seed=17);
            fitted=fit(template,X);future=10+randn(stream,4,90);
            T=transform(fitted,future);D=diagnostics(fitted,future);
            testCase.verifyFalse(template.IsFitted);
            testCase.verifyEqual(fitted.XLoadings'*fitted.XLoadings,eye(3),AbsTol=1e-10);
            testCase.verifyEqual(T,(future-fitted.Mean)*fitted.XLoadings,AbsTol=1e-10);
            testCase.verifyEqual(reconstruct(fitted,future),inverseTransform(fitted,T),AbsTol=1e-10);
            testCase.verifyEqual(D.OrthogonalDistance,sqrt(sum((future-reconstruct(fitted,future)).^2,2)),AbsTol=1e-10);
            testCase.verifyEqual(D.ScoreDistance,sqrt(sum(T.^2./fitted.ExplainedVariance',2)),AbsTol=1e-10);
        end

        function pcaTranslationAndOrthogonalRotationAreEquivariant(testCase)
            [~,X]=contaminatedPredictors();
            stream=RandStream('mt19937ar','Seed',testSupport.seed(42));[R,~]=qr(randn(stream,8));shift=1:8;
            first=fit(patworks.decomposition.RobustPCA(NumComponents=2),X);
            second=fit(patworks.decomposition.RobustPCA(NumComponents=2),X*R+shift);
            testCase.verifyEqual(second.XLoadings*second.XLoadings',R'*(first.XLoadings*first.XLoadings')*R,AbsTol=1e-8);
            testCase.verifyEqual(second.Mean,first.Mean*R+shift,AbsTol=1e-8);
        end
    end

    methods (Test)
        function fitsPreserveCallerRngAndCreateNoFiguresOrOutput(testCase)
            [~,X]=contaminatedPredictors(); %#ok<ASGLU>
            before=rng;figuresBefore=findall(groot,'Type','figure');
            output=evalc('fitted=fit(patworks.decomposition.RobustPCA(NumComponents=2),X);');
            testCase.verifyEqual(rng,before);
            testCase.verifyEqual(findall(groot,'Type','figure'),figuresBefore);
            testCase.verifyEmpty(strtrim(output));
            testCase.verifyEqual(fitted.Execution.Method,"serial");
        end
        function pcaRankADataHasZeroOrthogonalCutoff(testCase)
            % Calibration spectra of exact rank 2 (A = 2): every training OD
            % is rounding noise, so RobustPCA counts it as 0 and its
            % orthogonal cutoff is 0. The noise follows the row magnitude
            % (offsets), not only |x - mx|: with the tolerance
            % 64*eps(max|x - mx|)*sqrt(p) alone, training rows of offset or
            % ill-conditioned data were flagged as orthogonal outliers.
            % Loops over magnitudes, offsets, conditioning, data seeds and
            % the three routes (MCD, projection pursuit, classical).
            testCase.verifyEqual(patworks.decomposition.RobustPCA().OrthogonalRoundingLevel, 0);
            n = 40;
            p = 6;
            shape = linspace(1, 2, p);
            v = [0.3 -0.7 0.5 0.4 -0.2 0.6];
            for magnitude = [1e-3 1 1e3]
                for offset = [0 3]
                    for conditioning = [1 1e-2]
                        for seed = 1:3
                            stream = RandStream('mt19937ar', 'Seed', 1000 * seed + 10 * offset + round(log10(conditioning)));
                            P = randn(stream, 2, p);
                            X = magnitude * ((randn(stream, n, 2) .* [2 conditioning]) * P + offset * shape);
                            switch seed
                                case 1
                                    template = patworks.decomposition.RobustPCA(NumComponents=2, Seed=seed);
                                case 2
                                    template = patworks.decomposition.RobustPCA(NumComponents=2, Seed=seed, UseMCD=false);
                                otherwise
                                    template = patworks.decomposition.RobustPCA(NumComponents=2, Alpha=1);
                            end
                            model = fit(template, X);
                            label = sprintf('magnitude %g, offset %g, conditioning %g, seed %d', ...
                                magnitude, offset, conditioning, seed);
                            testCase.verifyEqual(model.OrthogonalCutoff, 0, label);
                            testCase.verifyGreaterThanOrEqual(model.OrthogonalRoundingLevel, 0, label);
                            testCase.verifyLessThan(model.OrthogonalRoundingLevel, 1e-10, label);
                            testCase.verifySize(model.OrthogonalSpan.Basis, [p 2], label);
                            % A unit direction in the residual space.
                            L = model.XLoadings;
                            r = v - (v * L) * L.';
                            r = r / norm(r);
                            % New rows: in the span (midpoint of two rows and
                            % a tenfold extrapolation) and off it by
                            % 1e-10 and 1e-3 times the magnitude.
                            Xnew = [(X(1, :) + X(2, :)) / 2; model.Mean + 10 * (X(3, :) - model.Mean); ...
                                model.Mean + magnitude * [1e-10; 1e-3] * r];
                            D = diagnostics(model, [X; Xnew]);
                            scoreInlier = D.ScoreDistance <= model.ScoreCutoff;
                            offSpan = [false(n + 2, 1); true; true];
                            % No training row is an orthogonal outlier, in
                            % fit and in diagnostics; off-span rows are.
                            testCase.verifyEqual(model.InlierMask, scoreInlier(1:n), label);
                            testCase.verifyEqual(D.InlierMask, scoreInlier & ~offSpan, label);
                            testCase.verifyEqual(D.InlierMask(1:n), model.InlierMask, label);
                            testCase.verifyEqual(D.OrthogonalDistance(n + 3:end), magnitude * [1e-10; 1e-3], ...
                                label, RelTol=1e-4);
                        end
                    end
                end
            end
        end

        function pcaFullRankCutoffUsesTheRawDistances(testCase)
            % Data of rank above A: every OD is far above its rounding
            % level, so the cutoff is the Wilson-Hilferty cutoff of the raw
            % training ODs (Hubert, Rousseeuw & Vanden Branden 2005) and
            % InlierMask compares the raw distances with both cutoffs: the
            % results of earlier releases, unchanged.
            n = 60;
            p = 8;
            for magnitude = [1e-3 1 1e3]
                for seed = 1:3
                    stream = RandStream('mt19937ar', 'Seed', 500 + seed);
                    [Q, ~] = qr(randn(stream, p));
                    X = randn(stream, n, 2) * diag([3 1.5]) * Q(:, 1:2).' + 0.05 * randn(stream, n, p) + 4;
                    X(1:4, :) = X(1:4, :) + 5 * Q(:, 3).';
                    X = magnitude * X;
                    model = fit(patworks.decomposition.RobustPCA(NumComponents=2, Seed=seed, ...
                        UseMCD=seed ~= 2), X);
                    label = sprintf('magnitude %g, seed %d', magnitude, seed);
                    testCase.verifyEqual(model.OrthogonalRoundingLevel, 0, label);
                    testCase.verifyEmpty(model.OrthogonalSpan, label);
                    D = diagnostics(model, X);
                    od = D.OrthogonalDistance;
                    testCase.verifyGreaterThan(min(od), 1e-6 * magnitude, label);
                    [location, scale] = patworks.internal.robust.uniMCD(od .^ (2/3), model.RobustSubsetSize);
                    expected = max(location + scale * patworks.internal.robust.normalQuantile(model.Confidence), 0) ^ (3/2);
                    testCase.verifyEqual(model.OrthogonalCutoff, expected, label, RelTol=1e-10);
                    raw = D.ScoreDistance <= model.ScoreCutoff & od <= model.OrthogonalCutoff;
                    testCase.verifyEqual(model.InlierMask, raw, label);
                    testCase.verifyEqual(D.InlierMask, model.InlierMask, label);
                    testCase.verifyFalse(any(model.InlierMask(1:4)), label);
                end
            end
        end

        function pcaProjectionPursuitKeepsAnExactFitMajority(testCase)
            % 30 clean rows of exact rank 3, the third direction weak
            % (relative scale down to 1e-6), and 5 rows far off their span:
            % X has rank 6 > K, so projection pursuit refines the initial
            % subspace from a subset of exact rank K. The clean rows' ODs
            % (to the refinement subspace and to the final loadings, whose
            % weak direction is accurate only to eps*cond^2) are rounding
            % noise: no clean row leaves the refined subset or is an
            % orthogonal outlier, the cutoff is 0, and every outlier is
            % flagged. With the row-rounding tolerance alone the clean
            % rows of the ill-conditioned fits were flagged.
            % Offsets up to 1e4 check that the rounding level of the
            % refinement, computed on the scores of the centred data, is
            % sized from the original rows.
            p = 6;
            for weak = [1 1e-2 1e-4 1e-6]
                for offset = [0 5 1e4]
                    for seed = 1:3
                        stream = RandStream('mt19937ar', 'Seed', 700 + seed);
                        [Q, ~] = qr(randn(stream, p));
                        clean = (randn(stream, 30, 3) .* [1 0.5 weak]) * Q(:, 1:3).' + offset;
                        typical = median(sqrt(sum((clean - mean(clean, 1)) .^ 2, 2)));
                        outliers = (randn(stream, 5, 3) .* [1 0.5 weak]) * Q(:, 1:3).' + offset + ...
                            10 * typical * (randn(stream, 5, 3) * Q(:, 4:6).') / sqrt(3);
                        X = [clean; outliers];
                        model = fit(patworks.decomposition.RobustPCA(NumComponents=3, UseMCD=false, ...
                            Seed=seed), X);
                        label = sprintf('weak %g, offset %g, seed %d', weak, offset, seed);
                        testCase.verifyEqual(model.Metadata.Route, "projection-pursuit", label);
                        testCase.verifyEqual(model.Rank, p, label);
                        testCase.verifyEqual(model.HSubsets.Refined, (1:30)', label);
                        testCase.verifySize(model.OrthogonalSpan.Basis, [p 3], label);
                        testCase.verifyEqual(model.OrthogonalCutoff, 0, label);
                        D = diagnostics(model, X);
                        scoreInlier = D.ScoreDistance <= model.ScoreCutoff;
                        testCase.verifyEqual(model.InlierMask, [scoreInlier(1:30); false(5, 1)], label);
                        testCase.verifyEqual(D.InlierMask, model.InlierMask, label);
                    end
                end
            end
        end

        function pcaGrossOutliersDoNotFlagAnExactFitMajority(testCase)
            % 92 rows of exact rank 2 and 8 gross outliers of size 1e4 or
            % 1e6. The MCD route's centre starts from the mean over every
            % row, whose rounding (about eps*1e6 off the span) once made
            % every clean OD exceed its rounding level; the centre is now
            % put on the span of the reweighted rows.
            p = 6;
            for big = [1e4 1e6]
                for seed = 1:3
                    stream = RandStream('mt19937ar', 'Seed', 800 + seed);
                    [Q, ~] = qr(randn(stream, p));
                    clean = (randn(stream, 92, 2) .* [2 1]) * Q(:, 1:2).' + 3;
                    X = [clean; big * randn(stream, 8, p)];
                    model = fit(patworks.decomposition.RobustPCA(NumComponents=2, Seed=seed), X);
                    label = sprintf('outliers %g, seed %d', big, seed);
                    testCase.verifySize(model.OrthogonalSpan.Basis, [p 2], label);
                    testCase.verifyEqual(model.OrthogonalCutoff, 0, label);
                    D = diagnostics(model, X);
                    scoreInlier = D.ScoreDistance <= model.ScoreCutoff;
                    testCase.verifyEqual(model.InlierMask, [scoreInlier(1:92); false(8, 1)], label);
                    testCase.verifyEqual(D.InlierMask, model.InlierMask, label);
                end
            end
        end

        function pcaReportedDistanceMatchesTheModelWhenMcdKeepsItsRawSubset(testCase)
            % 70 rows on a plane (offset 5) and 30 rows off it by 0.3 to 3.
            % FAST-MCD's raw subset can hold some off-plane rows that its
            % reweighting drops; when the reweighted covariance is singular
            % the raw estimate is kept, so the span of the reweighted rows
            % is not the model's. The reported OD must then be the model's
            % residual (the span is not used), and the centre is not moved.
            p = 6;
            for seed = 1:5
                stream = RandStream('mt19937ar', 'Seed', 1100 + seed);
                [Q, ~] = qr(randn(stream, p));
                planar = (randn(stream, 70, 2) .* [2 1]) * Q(:, 1:2).' + 5;
                offPlane = (randn(stream, 30, 2) .* [2 1]) * Q(:, 1:2).' + 5 + ...
                    (0.3 + 2.7 * rand(stream, 30, 1)) .* (randn(stream, 30, 4) * Q(:, 3:6).') / 2;
                X = [planar; offPlane];
                model = fit(patworks.decomposition.RobustPCA(NumComponents=2, Seed=seed), X);
                label = sprintf('seed %d', seed);
                D = diagnostics(model, X);
                scale = max(abs(X), [], 'all');
                testCase.verifyEqual(D.OrthogonalDistance, sqrt(sum(D.Residuals .^ 2, 2)), label, ...
                    AbsTol=1e-9 * scale);
                if ~isempty(model.OrthogonalSpan)
                    B = model.OrthogonalSpan.Basis;
                    testCase.verifyLessThan(norm(B.' - (B.' * model.XLoadings) * model.XLoadings.'), 1e-9, label);
                end
            end
        end

        function pcaOffsetSpectraOfRankAHaveAZeroCutoff(testCase)
            % Spectra with offset 1 and variation 0.01, of exact rank 2.
            % The rounding of the entries (eps(1), not eps of the centred
            % spread) used to count as extra rank before FAST-MCD; the
            % rounding-level rank test now drops it (Rank is 2, see
            % RobustOffsetTest). The span is found, so the cutoff is 0 and
            % no row is an orthogonal outlier.
            for seed = 1:3
                stream = RandStream('mt19937ar', 'Seed', 900 + seed);
                X = 1 + 0.01 * (randn(stream, 40, 2) .* [2 1]) * randn(stream, 2, 50);
                model = fit(patworks.decomposition.RobustPCA(NumComponents=2, Seed=seed), X);
                label = sprintf('seed %d', seed);
                testCase.verifySize(model.OrthogonalSpan.Basis, [50 2], label);
                testCase.verifyEqual(model.OrthogonalCutoff, 0, label);
                D = diagnostics(model, X);
                testCase.verifyEqual(model.InlierMask, D.ScoreDistance <= model.ScoreCutoff, label);
            end
        end

        function pcaSpuriousRoundingRankStillFindsTheSpan(testCase)
            % The path the test above used to take: offset 10 makes the
            % entries' rounding count as rank under max(n,p)*eps(s1)
            % (third singular value about 8e-14 of the first, threshold
            % 1.1e-14). UseMCD=false keeps that rank (the rounding-level
            % reduction applies only to the MCD route), so projection
            % pursuit runs with the spurious dimensions; the span is still
            % found, the cutoff is 0 and no row is an orthogonal outlier.
            for seed = 1:3
                stream = RandStream('mt19937ar', 'Seed', 900 + seed);
                X = 10 + 0.01 * (randn(stream, 40, 2) .* [2 1]) * randn(stream, 2, 50);
                model = fit(patworks.decomposition.RobustPCA(NumComponents=2, Seed=seed, ...
                    UseMCD=false), X);
                label = sprintf('seed %d', seed);
                testCase.verifyGreaterThan(model.Rank, 2, label);
                testCase.verifySize(model.OrthogonalSpan.Basis, [50 2], label);
                testCase.verifyEqual(model.OrthogonalCutoff, 0, label);
                D = diagnostics(model, X);
                testCase.verifyEqual(model.InlierMask, D.ScoreDistance <= model.ScoreCutoff, label);
            end
        end

        function plsIllConditionedRankAFlagsAnOffSpanRow(testCase)
            % X of exact rank 2 with conditioning 1e5 (score SDs 1 and
            % 1e-5), Alpha=1. SIMPLS weights are accurate only to
            % eps*cond^2 in the weak direction, so the model's projector
            % misses the span by order 1 there: a new row with a large
            % weak coordinate had a model OD of order its norm, and the
            % worst-case tolerance 2*rho*||d|| hid rows far off the span.
            % The OD is now the distance to the span: 0 (at rounding) for
            % the in-span row, 1e-3 of the row norm for the off-span row,
            % which sampleDiagnostics flags.
            n = 40;
            p = 6;
            for seed = 1:5
                stream = RandStream('mt19937ar', 'Seed', 950 + seed);
                scores = randn(stream, n, 2) .* [1 1e-5];
                X = scores * randn(stream, 2, p) + 3;
                y = scores * [1; 3e4] + 0.01 * randn(stream, n, 1);
                model = fit(patworks.regression.RobustPLS(NumComponents=2, Alpha=1), X, y);
                label = sprintf('seed %d', seed);
                testCase.assertEqual(model.NumComponentsFitted, 2, label);
                testCase.verifySize(model.OrthogonalSpan.Basis, [p 2], label);
                % Weak in-span direction and an off-span direction from an
                % independent SVD.
                [~, ~, V] = svd(X - mean(X, 1));
                typical = median(sqrt(sum((X - model.XMean) .^ 2, 2)));
                Xnew = model.XMean + typical * [V(:, 2).'; V(:, 2).' + 1e-3 * V(:, 3).'];
                ynew = predict(model, Xnew);
                D = diagnostics(model, Xnew, ynew);
                testCase.verifyLessThan(D.OrthogonalDistance(1), 1e-9 * typical, label);
                testCase.verifyEqual(D.OrthogonalDistance(2), 1e-3 * typical, label, RelTol=1e-6);
                [T, limits] = patworks.diagnostics.sampleDiagnostics(model, [X; Xnew], ...
                    Y=[y; ynew], TrainingRows=1:n, Confidence=model.Confidence);
                testCase.verifyEqual(limits.OrthogonalCutoff, 0, label);
                testCase.verifyEqual(T.ReducedQ(1:n + 1), zeros(n + 1, 1), label);
                testCase.verifyGreaterThan(T.ReducedQ(n + 2), 1, label);
            end
        end

        function plsSpanComesFromTheRowsTheRobustFitKeeps(testCase)
            % 39 rows with X of exact rank 2 and one calibration row far
            % off their span. The joint ROBPCA reweighting drops that row,
            % so the span of the kept rows defines the model: the cutoff is
            % 0, no clean row is an orthogonal outlier, and the off-span
            % row is flagged with its full distance.
            p = 6;
            for seed = 1:3
                stream = RandStream('mt19937ar', 'Seed', 990 + seed);
                [Q, ~] = qr(randn(stream, p));
                scores = randn(stream, 40, 2) .* [2 1];
                X = scores * Q(:, 1:2).' + 1;
                X(40, :) = X(40, :) + 5 * Q(:, 3).';
                y = scores * [1; -0.5] + 0.1 * randn(stream, 40, 1);
                model = fit(patworks.regression.RobustPLS(NumComponents=2, RobustComponents=3, ...
                    Seed=seed), X, y);
                label = sprintf('seed %d', seed);
                testCase.verifySize(model.OrthogonalSpan.Basis, [p 2], label);
                testCase.verifyEqual(model.OrthogonalCutoff, 0, label);
                D = diagnostics(model, X, y);
                testCase.verifyEqual(D.OrthogonalDistance(40), 5, label, RelTol=1e-10);
                responseInlier = D.ResponseDistance <= model.ResponseCutoff;
                testCase.verifyEqual(model.InlierMask, [responseInlier(1:39); false], label);
                testCase.verifyEqual(D.InlierMask, model.InlierMask, label);
            end
        end

        function pcaRejectsConstantAndExcessiveComponents(testCase)
            testCase.verifyError(@() fit(patworks.decomposition.RobustPCA(),ones(20,4)), ...
                'patworks:robust:ZeroRank');
            testCase.verifyError(@() fit(patworks.decomposition.RobustPCA(NumComponents=3),[(1:20)' (1:20)'.^2]), ...
                'patworks:robust:TooManyComponents');
        end
        function pcaRejectsUnfittedAndFeatureMismatch(testCase)
            X=[(1:30)',sin((1:30)'),cos((1:30)')];
            fitted=fit(patworks.decomposition.RobustPCA(NumComponents=2),X);
            testCase.verifyError(@() transform(patworks.decomposition.RobustPCA(),X),'patworks:estimator:NotFitted');
            testCase.verifyError(@() diagnostics(fitted,X(:,1:2)),'patworks:estimator:FeatureMismatch');
        end
        function pcaMetadataUsesComponentNames(testCase)
            a=(0:39)'*2*pi/40;X=[cos(a),sin(a),cos(2*a)];
            fitted=fit(patworks.decomposition.RobustPCA(NumComponents=2),X);
            M=transformMetadata(fitted,struct('XAxis',1:3,'SampleID',(1:40)'));
            testCase.verifyFalse(isfield(M,'XAxis'));
            testCase.verifyEqual(M.FeatureNames,["robpca0","robpca1"]);
            testCase.verifyEqual(M.SampleID,(1:40)');
        end
        function plsFullCoverageMatchesIndependentLeastSquares(testCase)
            a=(0:63)'*2*pi/64;X=[2*cos(a),sin(a)]+[3 -5];Y=4+X*[2;-3]+.2*cos(2*a);
            fitted=fit(patworks.regression.RobustPLS(NumComponents=2,Alpha=1),X,Y);
            independent=[X ones(64,1)]\Y;
            testCase.verifyEqual(fitted.Coef,independent(1:2)',AbsTol=1e-10);
            testCase.verifyEqual(fitted.Intercept,independent(3),AbsTol=1e-10);
            testCase.verifyEqual(predict(fitted,X),[X ones(64,1)]*independent,AbsTol=1e-10);
        end
        function plsSupportsMultipleResponsesAndCalibrationTransforms(testCase)
            a=(0:79)'*2*pi/80;X=[2*cos(a),sin(a)]+[3 -5];
            Y=X*[2 -1;-3 4]+[7 -2]+[.1*cos(2*a),.2*sin(2*a)];
            fitted=fit(patworks.regression.RobustPLS(NumComponents=2,Alpha=1),X,Y);
            future=[2 4;-3 1;8 -6];reference=[X ones(80,1)]\Y;
            T=transform(fitted,future);
            testCase.verifyEqual(predict(fitted,future),[future ones(3,1)]*reference,AbsTol=1e-10);
            testCase.verifyEqual(T,(future-fitted.XMean)*fitted.XRotations,AbsTol=1e-11);
            testCase.verifyEqual(reconstruct(fitted,future),T*fitted.XLoadings'+fitted.XMean,AbsTol=1e-11);
            testCase.verifySize(diagnostics(fitted,future,[future ones(3,1)]*reference).ResponseResiduals,[3 2]);
        end
        function plsResistsBadLeverageAndResponseContamination(testCase)
            [X,Y,Xtest,Ytest]=contaminatedRegression();
            robust=fit(patworks.regression.RobustPLS(NumComponents=2,NumTrials=100),X,Y);
            classical=[X ones(size(X,1),1)]\Y;
            robustError=norm(predict(robust,Xtest)-Ytest);
            classicalError=norm([Xtest ones(size(Xtest,1),1)]*classical-Ytest);
            testCase.verifyLessThan(robustError,.25*classicalError);
            testCase.verifyLessThanOrEqual(nnz(robust.TrainingWeights(81:end)),2);
        end
        function plsDiagnosticsUseCalibrationResidualCovariance(testCase)
            a=(0:63)'*2*pi/64;X=[cos(a),sin(a)];Y=2+X*[3;-1]+.15*cos(2*a);
            fitted=fit(patworks.regression.RobustPLS(NumComponents=2,Alpha=1),X,Y);
            D=diagnostics(fitted,X,Y);
            testCase.verifyEqual(D.ResponseResiduals,Y-predict(fitted,X),AbsTol=1e-12);
            testCase.verifyEqual(D.ResponseDistance,abs(D.ResponseResiduals)/sqrt(fitted.ResidualCovariance),AbsTol=1e-10);
            testCase.verifyEqual(score(fitted,X,Y),patworks.metrics.r2(Y,predict(fitted,X)),AbsTol=1e-12);
        end
        function plsResidualCovarianceCountsTheFittedCoefficients(testCase)
            % Alpha=1 is least squares of Y on [1 T]: the residual
            % variance divides by n - A - 1. Up to 0.20 it divided by n - 1.
            a=(0:19)'*2*pi/20;X=[cos(a),sin(a),cos(2*a)+.1*sin(3*a)];
            Y=1+X*[2;-1;.5]+.2*sin(5*a+1);
            fitted=fit(patworks.regression.RobustPLS(NumComponents=2,Alpha=1),X,Y);
            residual=Y-predict(fitted,X);
            testCase.verifyEqual(fitted.ResidualCovariance,sum(residual.^2)/(20-2-1),RelTol=1e-10);
        end
        function plsResponseLimitHoldsItsLevelOnCleanData(testCase)
            % Clean Gaussian data: about 1 - Confidence = 2.5% of the
            % samples exceed the response cutoff. Without the 0.975
            % trimming consistency factor about 3.9% did.
            stream=RandStream('mt19937ar','Seed',2027);
            n=3000;X=randn(stream,n,4);Y=X*[1;-.5;.3;0]+randn(stream,n,1);
            fitted=fit(patworks.regression.RobustPLS(NumComponents=2,NumTrials=50,Seed=1),X,Y);
            D=diagnostics(fitted,X,Y);
            rate=mean(D.ResponseDistance>fitted.ResponseCutoff);
            testCase.verifyGreaterThan(rate,.016);
            testCase.verifyLessThan(rate,.034);
        end
        function plsMissingResponsesAndRankReject(testCase)
            X=[(1:30)',sin((1:30)'),cos((1:30)')];
            testCase.verifyError(@() fit(patworks.regression.RobustPLS(),X),'patworks:regression:MissingResponses');
            testCase.verifyError(@() fit(patworks.regression.RobustPLS(NumComponents=4),X,X(:,1)), ...
                'patworks:robust:TooManyComponents');
        end
        function exactFitResidualsHaveZeroDistanceAndNovelErrorsInfinite(testCase)
            a=(0:63)'*2*pi/64;X=[cos(a),sin(a)];Y=2+X*[3;-1];
            fitted=fit(patworks.regression.RobustPLS(NumComponents=2,Alpha=1),X,Y);
            exact=diagnostics(fitted,X,Y);novel=diagnostics(fitted,X,Y+.1);
            testCase.verifyEqual(predict(fitted,X),Y,AbsTol=1e-11);
            testCase.verifyEqual(exact.ResponseDistance,zeros(64,1));
            testCase.verifyEqual(novel.ResponseDistance,Inf(64,1));
        end
        function exhaustedPredictiveCovarianceReturnsTheValidShorterFit(testCase)
            a=(0:63)'*2*pi/64;X=[cos(a),sin(a)];Y=2+X*[3;-1];
            fitted=fit(patworks.regression.RobustPLS(NumComponents=2,Alpha=1),X,Y);
            testCase.verifyEqual(fitted.NumComponents,2);
            testCase.verifyEqual(fitted.NumComponentsFitted,1);
            testCase.verifyEqual(fitted.TerminationReason,"predictive-covariance-exhausted");
            testCase.verifyEqual(predict(fitted,X),Y,AbsTol=1e-11);
            testCase.verifySize(transform(fitted,X),[64 1]);
        end
        function pcaOutlierFlagsAreIndependentOfCompanionRows(testCase)
            t=(-20:20)';X=[t 2*t];
            fitted=fit(patworks.decomposition.RobustPCA(NumComponents=1),X);
            single=diagnostics(fitted,[1 2.001]);batch=diagnostics(fitted,[1 2.001;1e20 2e20]);
            testCase.verifyFalse(single.InlierMask);
            testCase.verifyEqual(batch.InlierMask(1),single.InlierMask);
            testCase.verifyEqual(batch.OrthogonalDistance(1),single.OrthogonalDistance,AbsTol=1e-12);
        end
        function singularResponseDistanceIsIndependentOfCompanionRows(testCase)
            a=(0:63)'*2*pi/64;X=[cos(a),sin(a)];Y=2+X*[3;-1];
            fitted=fit(patworks.regression.RobustPLS(NumComponents=2,Alpha=1),X,Y);
            query=[1 0;1e20 0];observed=predict(fitted,query)+[.001;0];
            single=diagnostics(fitted,query(1,:),observed(1,:));batch=diagnostics(fitted,query,observed);
            testCase.verifyEqual(single.ResponseDistance,Inf);
            testCase.verifyEqual(batch.ResponseDistance(1),single.ResponseDistance);
            testCase.verifyEqual(batch.InlierMask(1),single.InlierMask);
        end
        function reproducibleSeedAndFreshRefit(testCase)
            [~,X]=contaminatedPredictors();template=patworks.decomposition.RobustPCA(NumComponents=2,Seed=23);
            first=fit(template,X);second=fit(template,X);refitted=fit(first,X+4);
            testCase.verifyEqual(first.XLoadings,second.XLoadings);
            testCase.verifyEqual(first.Mean,second.Mean);
            testCase.verifyEqual(refitted.Mean,first.Mean+4,AbsTol=1e-10);
            testCase.verifyEqual(first.Mean,second.Mean);
        end
        function projectionWorksInsideNativePipeline(testCase)
            a=(0:63)'*2*pi/64;X=[cos(a),sin(a),.1*cos(2*a)];Y=X*[2;-3;0];
            template=patworks.Pipeline({patworks.decomposition.RobustPCA(NumComponents=2,Alpha=1),patworks.regression.MLR()});
            fitted=fit(template,X,Y);
            testCase.verifyFalse(template.IsFitted);
            testCase.verifyEqual(predict(fitted,X),Y,AbsTol=1e-10);
        end
        function crossValidationRefitsIndependentTrainingRows(testCase)
            a=(0:59)'*2*pi/60;X=[cos(a),sin(a)];Y=2+X*[3;-1]+.1*cos(2*a);
            template=patworks.Pipeline({patworks.preprocessing.StandardScaler(), ...
                patworks.regression.RobustPLS(NumComponents=2,Alpha=1,NumTrials=20)});
            result=patworks.modelSelection.crossValidate(template,X,Y,FoldIDs=repmat((1:3)',20,1), ...
                NJobs=1,ReturnModels=true,ReturnIndices=true,Scoring="rmse");
            independent=fit(template,X(result.TrainIndices{1},:),Y(result.TrainIndices{1},:));
            testCase.verifyFalse(template.IsFitted);
            testCase.verifyEqual(result.SplitPredictions{1},predict(independent,X(result.TestIndices{1},:)),AbsTol=1e-10);
            testCase.verifySize(result.OutOfFoldPredictions,[60 1]);
        end
    end
    methods (Test,TestTags={'Parallel','PCT'})
        function parforFoldsMatchSerialRobustFitsWithoutWarnings(testCase)
            requirePool(testCase);
            a=(0:59)'*2*pi/60;X=[cos(a),sin(a)];Y=2+X*[3;-1]+.1*cos(2*a);
            template=patworks.regression.RobustPLS(NumComponents=2,Alpha=1,NumTrials=20);
            folds=repmat((1:3)',20,1);
            serial=patworks.modelSelection.crossValidate(template,X,Y,FoldIDs=folds,NJobs=1);
            before=rng;
            parallel=testCase.verifyWarningFree(@()patworks.modelSelection.crossValidate( ...
                template,X,Y,FoldIDs=folds,NJobs=6,ReturnModels=true));
            testCase.verifyEqual(rng,before);
            testCase.verifyEqual(parallel.OutOfFoldPredictions,serial.OutOfFoldPredictions,AbsTol=1e-10);
            testCase.verifyEqual(parallel.Execution.Backend,"parfor");
            testCase.verifyEqual(parallel.FittedModels{1}.Execution.Method,"serial");
        end
    end
end

function [clean,X,truth]=contaminatedPredictors()
    stream=RandStream('mt19937ar','Seed',123);
    [Q,~]=qr(randn(stream,8));truth=Q(:,1:2);
    clean=randn(stream,80,2)*diag([3 1.5])*truth'+.015*randn(stream,80,8);
    X=[clean;randn(stream,14,2)*truth'+35*Q(:,3)'+.02*randn(stream,14,8)];
end

function [X,Y,Xtest,Ytest]=contaminatedRegression()
    stream=RandStream('mt19937ar','Seed',92);
    Xclean=randn(stream,80,2);Yclean=2+Xclean*[3;-2]+.03*randn(stream,80,1);
    Xbad=8+randn(stream,14,2);Ybad=-100+2*randn(stream,14,1);
    X=[Xclean;Xbad];Y=[Yclean;Ybad];Xtest=randn(stream,30,2);Ytest=2+Xtest*[3;-2];
end

function requirePool(testCase)
    testCase.assumeTrue(exist('gcp','file')==2 && license('test','Distrib_Computing_Toolbox'));
    pool=gcp('nocreate');
    if isempty(pool),pool=parpool('Threads',patworks.internal.parallelWorkerLimit());testCase.addTeardown(@()delete(pool));end
    testCase.assumeGreaterThanOrEqual(pool.NumWorkers,2);
end
