classdef DirectScoresAndTriageTest < matlab.unittest.TestCase
    %DirectScoresAndTriageTest - Verify Phase 4 SIMPLS, Direct-Scores PLS, direct-scores inner relations, and linked 3-way OutlierTriagePlot

    methods (TestClassSetup)
        function addProject(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test, TestTags = {'Stochastic'})
        function dsplsMatchesIKPLSWhileProvidingOrthonormalScores(testCase)
            stream = RandStream('mt19937ar', 'Seed', testSupport.seed(4101));
            X = randn(stream, 60, 180);
            Y = X(:, [5 30 90]) * [1.5 -0.4; 0.0 1.2; -0.9 0.7] + 0.08 * randn(stream, 60, 2);

            ik = patworks.regression.PLS(NumComponents=5, Scale=false, Algorithm=1).fit(X, Y);
            ds = patworks.regression.PLS(NumComponents=5, Scale=false, Algorithm="dspls").fit(X, Y);

            % Orthonormal X-scores (T'*T = I_5)
            testCase.verifyEqual(ds.XScores.' * ds.XScores, eye(5), AbsTol=1e-13);
            % Identical regression coefficients and variance ratios to NIPALS/IKPLS
            testCase.verifyEqual(ds.Coef, ik.Coef, RelTol=1e-12, AbsTol=1e-12);
            testCase.verifyEqual(ds.ExplainedXVarianceRatio, ik.ExplainedXVarianceRatio, AbsTol=1e-12);
            testCase.verifyEqual(ds.ExplainedYVarianceRatio, ik.ExplainedYVarianceRatio, AbsTol=1e-12);
            % Unit-norm XWeights preserved for VIPSelector compatibility
            vip = patworks.featureSelection.VIPSelector(ds, Threshold=1.0).fit(X, Y(:,1));
            testCase.verifyTrue(any(vip.SupportMask));
        end

        function simplsMatchesPLS1AndProvidesDistinctUndeflatedPLS2Subspace(testCase)
            stream = RandStream('mt19937ar', 'Seed', testSupport.seed(4102));
            X = randn(stream, 70, 150);
            y1 = X(:, [4 22 77]) * [2.0; -1.1; 0.8] + 0.1 * randn(stream, 70, 1);
            Y2 = X(:, [4 22 77 110]) * [1.2 0.3; 0 1.4; -0.6 0.5; 0.2 -0.9] + 0.15 * randn(stream, 70, 2);

            % PLS1: SIMPLS and IKPLS are mathematically identical
            ik1 = patworks.regression.PLS(NumComponents=4, Scale=false, Algorithm="ikpls1").fit(X, y1);
            sim1 = patworks.regression.PLS(NumComponents=4, Scale=false, Algorithm="simpls").fit(X, y1);
            testCase.verifyEqual(sim1.Coef, ik1.Coef, RelTol=1e-12, AbsTol=1e-12);
            testCase.verifyEqual(sim1.XScores.' * sim1.XScores, eye(4), AbsTol=1e-13);

            % PLS2: SIMPLS gives orthonormal scores and distinct multi-response subspace
            ik2 = patworks.regression.PLS(NumComponents=4, Scale=false, Algorithm="ikpls1").fit(X, Y2);
            sim2 = patworks.regression.PLS(NumComponents=4, Scale=false, Algorithm="simpls").fit(X, Y2);
            testCase.verifyEqual(sim2.XScores.' * sim2.XScores, eye(4), AbsTol=1e-13);
            relDiff = norm(sim2.Coef - ik2.Coef, 'fro') / norm(ik2.Coef, 'fro');
            testCase.verifyGreaterThan(relDiff, 1e-4);
            testCase.verifyLessThan(relDiff, 0.25);
        end

        function directScoresInnerRelationsReflectComponentYSignalSlope(testCase)
            stream = RandStream('mt19937ar', 'Seed', testSupport.seed(4103));
            X = randn(stream, 50, 80);
            % Strong signal in 1 direction, remaining LVs mostly noise
            y = 4.0 * X(:, 1) + 0.05 * randn(stream, 50, 1);
            mdl = patworks.regression.PLS(NumComponents=4, Scale=false).fit(X, y);

            relDS = patworks.inspector.plsInnerRelations(mdl, X, y, YScoreMode="direct-scores");
            testCase.verifyEqual(vecnorm(relDS.XScores, 2, 1), ones(1, 4), AbsTol=1e-12);

            % Slope of u_a vs orthonormal t_a equals sqrt(SSQ_Y,a): LV1 >> LV4
            slope1 = (relDS.XScores(:,1).' * relDS.YScores(:,1));
            slope4 = (relDS.XScores(:,4).' * relDS.YScores(:,4));
            testCase.verifyGreaterThan(slope1, 5 * abs(slope4));
        end

        function outlierTriageSeparatesArchetypesAndSynchronizesWithInnerRelations(testCase)
            stream = RandStream('mt19937ar', 'Seed', testSupport.seed(4104));
            wn = linspace(1000, 1800, 100);
            peak = exp(-((wn - 1400)/50).^2);
            conc = linspace(2, 4, 80).';
            % Sample 80: valid extreme-concentration anchor on true calibration line (good leverage!)
            conc(80) = 6.2;
            X = conc * peak + 0.008 * randn(stream, 80, 100);
            y = 2.0 * conc + 0.015 * randn(stream, 80, 1);
            % Sample 2: corrupted lab reference assay (Cook's D > 4/N!)
            conc(2) = 3.9;
            X(2,:) = conc(2) * peak;
            y(2) = 2.0 * conc(2) + 1.8;
            % Sample 10: unmodeled orthogonal spectral interferent spike (high Q, normal Y)
            X(10, 80:88) = X(10, 80:88) + 0.6;

            mdl = patworks.regression.PLS(NumComponents=1, Scale=false).fit(X, y);
            insp = patworks.inspector.PLSInspector(mdl, X, y);
            cleanup = onCleanup(@() insp.closeFigures()); %#ok<NASGU>

            [~, ~, triage] = insp.createOutlierTriagePlot(ViewMode="2d", Visible="off");
            [~, ~, inner] = insp.createInnerRelationsPlot(YScoreMode="direct-scores", Visible="off");

            T = triage.TriageTable;
            testCase.verifyEqual(T.Archetype(2), "influential-assay-suspect");
            testCase.verifyEqual(T.Archetype(10), "spectral-residual");
            testCase.verifyEqual(T.Archetype(80), "good-leverage");

            % Toggle 3D mode and verify SelectionLink bidirectional sync
            triage.setViewMode("3d");
            testCase.verifyEqual(triage.ViewMode, "3d");

            link = patworks.plotting.SelectionLink({triage, inner});
            cleanupLink = onCleanup(@() delete(link)); %#ok<NASGU>
            triage.selectSamples("calibration", 2);
            testCase.verifyEqual(numel(inner.Selection), 1);
            testCase.verifyEqual(inner.Selection(1).OriginalRow, 2);
        end
    end
end
