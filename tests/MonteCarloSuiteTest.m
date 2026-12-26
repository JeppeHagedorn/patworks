classdef MonteCarloSuiteTest < matlab.unittest.TestCase
    %MonteCarloSuiteTest - Verify Phase 3 MCMC, MC QbD Design Space, uncertainty propagation, MCCV, and bootstrap extensions

    methods (TestClassSetup)
        function addProject(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test, TestTags = {'Stochastic'})
        function bayesianCLSRecoversSimplexMixtureWithLinearBaselineDrift(testCase)
            stream = RandStream('mt19937ar', 'Seed', testSupport.seed(3101));
            p = 400;
            grid = linspace(-1, 1, p);
            S = [exp(-((grid + 0.4)/0.18).^2); ...
                 exp(-((grid - 0.0)/0.22).^2); ...
                 exp(-((grid - 0.45)/0.16).^2)];
            trueC = [0.55 0.30 0.15; 0.10 0.25 0.65];
            drift = [0.25 + 0.15*grid; -0.10 + 0.20*grid];
            X = trueC * S + drift + 0.008 * randn(stream, 2, p);

            res = patworks.regression.bayesianCLS(X, S, Constraint="simplex", ...
                BaselineOrder=1, NumDraws=600, NumWarmup=250, NumChains=3, Seed=42, NJobs=1);

            testCase.verifyEqual(sum(res.PosteriorMean, 2), [1; 1], AbsTol=1e-12);
            testCase.verifyTrue(all(res.CredibleLower(:) >= 0 & res.CredibleUpper(:) <= 1));
            % All six 95 % intervals cover the truth in only 77 % of data
            % sets, also with exact intervals; the next test checks the
            % coverage. An error above five posterior SDs has probability 1e-6
            % per fraction.
            testCase.verifyLessThanOrEqual(abs(res.PosteriorMean - trueC), 5*res.PosteriorSD);
            testCase.verifyEqual(res.PosteriorMean, trueC, AbsTol=0.025);
            testCase.verifyTrue(all(res.Diagnostics.SplitRHat(:) < 1.10));
            testCase.verifyTrue(all(res.Diagnostics.ESS(:) > 50));
        end

        function bayesianCLSIntervalsCoverTheTruthInRepeatedData(testCase)
            % Forty spectra of two known mixtures, each with its own noise.
            % 1. A 95 % interval misses the truth in about 5 % of the
            %    spectra. With the 5.2 % found for this design (the
            %    quantiles of 1800 correlated draws are a little noisy), the
            %    misses of a component are Binomial(40, 0.052): 11 or more
            %    have probability 4e-6.
            % 2. Away from the simplex boundary, and with flat priors, the
            %    posterior is the Student t of least squares on
            %    [spectra; 1; grid] with fractions that sum to one
            %    (p - 4 = 396 degrees of freedom). Its SD and 95 % width are
            %    known, so the averages over the spectra check the level and
            %    scale of the intervals without a random truth.
            % In 450 simulated averages (transcribed sampler) the SD
            % ratio was 0.98 to 1.02, the width ratio 0.97 to 1.02, and no
            % posterior mean was 0.3 standard errors from least squares.
            stream = RandStream('mt19937ar', 'Seed', testSupport.seed(3106));
            p = 400;
            grid = linspace(-1, 1, p);
            S = [exp(-((grid + 0.4)/0.18).^2); ...
                 exp(-((grid - 0.0)/0.22).^2); ...
                 exp(-((grid - 0.45)/0.16).^2)];
            trueC = repmat([0.55 0.30 0.15; 0.10 0.25 0.65], 20, 1);
            drift = repmat([0.25 + 0.15*grid; -0.10 + 0.20*grid], 20, 1);
            X = trueC * S + drift + 0.008 * randn(stream, 40, p);

            res = patworks.regression.bayesianCLS(X, S, Constraint="simplex", ...
                BaselineOrder=1, NumDraws=600, NumWarmup=250, NumChains=3, Seed=43, NJobs=1);

            missed = trueC < res.CredibleLower | trueC > res.CredibleUpper;
            testCase.verifyLessThanOrEqual(sum(missed, 1), 10);

            % Least squares: c = [0 0 1] + a*[1 0 -1; 0 1 -1], a free
            contrast = [1 0 -1; 0 1 -1];
            design = [contrast*S; ones(1, p); grid];
            coefficients = (X - S(3, :))/design;
            leastSquares = [0 0 1] + coefficients(:, 1:2)*contrast;
            residual = X - S(3, :) - coefficients*design;
            unscaled = inv(design*design.');
            variance = diag(contrast.'*unscaled(1:2, 1:2)*contrast).';
            standardError = sqrt(sum(residual.^2, 2)/(p - 4)*variance);
            t975 = 1.96597;   % Student t, 396 degrees of freedom

            testCase.verifyLessThan(abs(res.PosteriorMean - leastSquares)./standardError, 0.5);
            testCase.verifyEqual(mean(res.PosteriorSD./standardError, 1), ones(1, 3), AbsTol=0.05);
            width = res.CredibleUpper - res.CredibleLower;
            testCase.verifyEqual(mean(width./(2*t975*standardError), 1), ones(1, 3), AbsTol=0.06);
        end

        function designSpaceJointProbabilityUsesResidualCovariance(testCase)
            % Two responses of one model with residual correlation about 0.9
            % and upper specs only. The predictive law of a new run is a
            % bivariate t with n-p-q+1 = 27 degrees of freedom, location
            % yhat and scale (1+h)*S/27, S the residual SSCP (Peterson
            % 2004). P(both below USL) is computed by quadrature and
            % compared with the Monte Carlo value; drawing the responses
            % independently (up to 0.20) gives about the product of the
            % marginals, more than 0.05 lower.
            stream = RandStream('mrg32k3a', 'Seed', 3);
            schema = patworks.doe.FactorSchema("Temperature", Bounds=[0 10]);
            runs = table(linspace(0, 10, 30).', 'VariableNames', {'Temperature'});
            z = randn(stream, 30, 2);
            noise = 0.2*[z(:,1), 0.9*z(:,1) + sqrt(1 - 0.81)*z(:,2)];
            y = [1 + 0.5*runs.Temperature, 2 - 0.3*runs.Temperature] + noise;
            model = patworks.doe.ResponseSurfaceModel(schema, runs, y);
            point = 3;
            probe = patworks.doe.designSpaceMC(model, [-Inf Inf; -Inf Inf], GridSize=5, ...
                NumSimulations=100);
            [yhat, ~, ~, details] = model.predict(probe.GridTable(point, :), Interval="prediction");
            S = model.Residuals.'*model.Residuals;
            nu = 30 - 2 - 2 + 1;
            scale = sqrt((1 + details.Leverage)*diag(S).'/nu);
            usl = yhat + 1.1*scale;
            rho = S(1,2)/sqrt(S(1,1)*S(2,2));
            a = (usl - yhat)./scale;
            Phi = @(x) 0.5*erfc(-x/sqrt(2));
            phi = @(x) exp(-x.^2/2)/sqrt(2*pi);
            bivariateNormal = @(x1, x2) integral(@(t) phi(t).*Phi((x2 - rho*t)/sqrt(1 - rho^2)), -Inf, x1);
            chiDensity = @(w) exp((nu/2 - 1)*log(w) - w/2 - (nu/2)*log(2) - gammaln(nu/2));
            joint = integral(@(w) arrayfun(@(v) bivariateNormal(a(1)*sqrt(v/nu), a(2)*sqrt(v/nu)), w) ...
                .*chiDensity(w), 0, Inf, RelTol=1e-8);
            marginal = 1 - 0.5*betainc(nu./(nu + a.^2), nu/2, 0.5);

            ds = patworks.doe.designSpaceMC(model, [-Inf usl(1); -Inf usl(2)], GridSize=5, ...
                NumSimulations=40000, Seed=11);

            testCase.verifyEqual(ds.JointProbability(point), joint, AbsTol=0.008);
            testCase.verifyEqual(squeeze(ds.MarginalProbability(point, :)), marginal, AbsTol=0.008);
            testCase.verifyGreaterThan(joint - prod(marginal), 0.05);
        end

        function designSpaceMCAndPlotCaptureJointMultiCQACompliance(testCase)
            stream = RandStream('mt19937ar', 'Seed', testSupport.seed(3102));
            schema = patworks.doe.FactorSchema(["Temperature","Speed"], ...
                Bounds=[50 90; 100 300], Units=["degC","rpm"]);
            [T, Sp] = meshgrid(linspace(50, 90, 5), linspace(100, 300, 5));
            runs = table(T(:), Sp(:), 'VariableNames', {'Temperature','Speed'});
            % CQA 1 centered optimal around (70, 200); CQA 2 increases with Temperature
            y1 = 98 - 0.015*(runs.Temperature - 70).^2 - 0.0004*(runs.Speed - 200).^2 + 0.25*randn(stream, 25, 1);
            y2 = 0.8 + 0.03*(runs.Temperature - 50) + 0.08*randn(stream, 25, 1);
            rsm = patworks.doe.ResponseSurfaceModel(schema, runs, [y1 y2], Model="quadratic");

            ds = patworks.doe.designSpaceMC(rsm, [95 102; 0.5 1.7], ...
                GridSize=25, NumSimulations=2000, MinProbability=0.90, ...
                ResponseNames=["Assay","Impurity"], Seed=77);

            testCase.verifySize(ds.JointProbability, [25 25]);
            testCase.verifyGreaterThan(ds.DesignSpaceFraction, 0.05);
            testCase.verifyLessThan(ds.DesignSpaceFraction, 0.95);
            testCase.verifyTrue(all(ds.JointProbability <= min(ds.MarginalProbability, [], 3) + 1e-12, 'all'));

            [fig, ax, h] = patworks.plotting.plotDesignSpace(ds, DesignRuns=runs, Visible="off");
            cleanup = onCleanup(@() close(fig)); %#ok<NASGU>
            testCase.verifyTrue(isgraphics(ax, 'axes'));
            testCase.verifyTrue(isgraphics(h.Boundary));
            testCase.verifyTrue(isgraphics(h.MetricsBox));
        end

        function propagateSpectralUncertaintyDecomposesInstrumentSources(testCase)
            stream = RandStream('mt19937ar', 'Seed', testSupport.seed(3103));
            wn = linspace(900, 1700, 200);
            c = linspace(1, 10, 40).';
            peak = exp(-((wn - 1300)/45).^2);
            X = c * peak + 0.005 * randn(stream, 40, 200);
            pipe = patworks.Pipeline({ ...
                patworks.preprocessing.SNV(), ...
                patworks.regression.PLS(NumComponents=2, Scale=false)}).fit(X, c);

            rep = patworks.validation.propagateSpectralUncertainty(pipe, X(1:6,:), ...
                Axis=wn, NoiseSD=0.01, ShiftSD=1.2, BaselineOffsetSD=0.05, ...
                NumSimulations=300, Seed=101);

            testCase.verifySize(rep.TotalAnalyticalSD, [6 1]);
            testCase.verifyTrue(all(rep.IntervalLower < rep.IntervalUpper));
            % SNV eliminates pure constant additive offset, while shift and noise contribute positive SD
            testCase.verifyGreaterThan(mean(rep.Components.ShiftSD), 0);
            testCase.verifyGreaterThan(mean(rep.Components.NoiseSD), 0);
        end

        function propagateSpectralUncertaintyTilesPerRowMetadata(testCase)
            % Each stacked copy of a spectrum must be predicted with that
            % spectrum's own metadata. Up to 0.20 the N-row Metadata went
            % with the N*m stacked rows; the size error was swallowed and
            % predict was retried without metadata.
            wn = linspace(900, 1700, 60);
            c = linspace(1, 10, 20).';
            X = c * exp(-((wn - 1300)/45).^2) + 0.01*sin((1:20).' * (1:60));
            factor = 1 + 0.1*(1:20).';
            pipe = patworks.Pipeline({ ...
                patworks.adaptation.MetadataFunctionTransformer(Func="scaleByFactor", ...
                    MetadataFields="factor"), ...
                patworks.regression.PLS(NumComponents=2)});
            pipe = fit(pipe, X, c, Metadata=struct('factor', factor));
            rows = 1:5;
            rep = patworks.validation.propagateSpectralUncertainty(pipe, X(rows, :), ...
                Axis=wn, NoiseSD=1e-9, NumSimulations=40, Seed=3, ...
                Metadata=struct('factor', factor(rows)));
            nominal = predict(pipe, X(rows, :), Metadata=struct('factor', factor(rows)));
            testCase.verifyEqual(rep.NominalPrediction, nominal, AbsTol=1e-10);
            testCase.verifyEqual(rep.MonteCarloMean, nominal, AbsTol=1e-6);

            % Errors other than an unsupported Metadata option surface.
            testCase.verifyError(@() patworks.validation.propagateSpectralUncertainty(pipe, ...
                X(rows, :), NoiseSD=0.01, NumSimulations=20, ...
                Metadata=struct('other', 1)), 'patworks:adaptation:MissingMetadata');
        end

        function wildMovingBlockSupTAndJackknifePlusBootstrapWorkCleanly(testCase)
            stream = RandStream('mt19937ar', 'Seed', testSupport.seed(3104));
            X = randn(stream, 36, 40);
            y = X(:, 1:3) * [2.0; -1.5; 0.8] + 0.1 * randn(stream, 36, 1);
            Xquery = randn(stream, 8, 40);
            yQueryTrue = Xquery(:, 1:3) * [2.0; -1.5; 0.8];
            groups = repelem((1:12).', 3, 1);

            [resCase, ~] = patworks.modelSelection.bootstrapPLS(3, X, y, ...
                NumBootstraps=80, Method="percentile", QueryX=Xquery, Seed=12, NJobs=1);
            testCase.verifyTrue(isfield(resCase, 'OOBPrediction'));
            testCase.verifyTrue(isfield(resCase, 'QueryPrediction'));
            testCase.verifyTrue(all(resCase.QueryPrediction.Lower < resCase.QueryPrediction.Upper));
            covered = mean(resCase.QueryPrediction.Lower <= yQueryTrue & yQueryTrue <= resCase.QueryPrediction.Upper);
            testCase.verifyGreaterThanOrEqual(covered, 0.75);

            % Simultaneous sup-t band must strictly enclose or equal symmetric studentized width
            regBlock = resCase.RegressionCoefficients;
            testCase.verifyTrue(all(regBlock.SimultaneousUpper - regBlock.SimultaneousLower >= ...
                regBlock.Upper - regBlock.Lower - 1e-12));

            h = patworks.plotting.plotBootstrapCI(resCase, "reg", 1, BandType="simultaneous", Visible="off");
            cleanupPlot = onCleanup(@() close(h.Figure)); %#ok<NASGU>
            testCase.verifyTrue(contains(string(h.Axes(1).Title.String), "Simultaneous"));

            % Cluster-wild Mammen and moving-block modes
            [resWild, ~] = patworks.modelSelection.bootstrapPLS(3, X, y, ...
                NumBootstraps=60, Method="percentile", Resample="wild-mammen", Groups=groups, Seed=15, NJobs=1);
            testCase.verifyEqual(resWild.NumValid, 60);

            [resBlock, ~] = patworks.modelSelection.bootstrapPLS(3, X, y, ...
                NumBootstraps=60, Method="bc", Resample="moving-block", BlockLength=4, Seed=19, NJobs=1);
            testCase.verifyEqual(resBlock.NumValid, 60);
        end

        function mccvOutlierMapSeparatesYAssaySpikeFromInliers(testCase)
            stream = RandStream('mt19937ar', 'Seed', testSupport.seed(3105));
            X = randn(stream, 45, 50);
            y = X(:, 1:3) * [1.8; -1.2; 0.9] + 0.05 * randn(stream, 45, 1);
            % Corrupt reference lab value on Sample 2 without corrupting X(2,:)
            % (a spike of 6 is 2.6 SDs of y and stays below the cut-off in
            % 3 % of data sets; at 20 the error of sample 2 was at least 1.8
            % times the cut-off in 400 simulated sets)
            y(2) = y(2) + 20.0;

            mccv = patworks.outliers.mccvOutlierMap(3, X, y, NumResamples=120, Seed=55, NJobs=1);
            testCase.verifyTrue(ismember(2, mccv.FlaggedIndices));
            testCase.verifyTrue(ismember(mccv.Category(2), ["y-error-suspect","joint-outlier"]));

            [fig, ax, h] = patworks.plotting.plotMCCVOutliers(mccv, Visible="off");
            cleanup = onCleanup(@() close(fig)); %#ok<NASGU>
            testCase.verifyTrue(isgraphics(ax, 'axes'));
            testCase.verifyTrue(isgraphics(h.MeanCutoffLine));
        end
    end
end
