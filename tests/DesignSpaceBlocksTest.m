classdef DesignSpaceBlocksTest < matlab.unittest.TestCase
    %DesignSpaceBlocksTest - designSpaceMC in simulation blocks equals one draw of everything
    %   The reference forms every draw at once, grid points by simulations,
    %   from the same random stream, as release 1.2.0 did. For two responses
    %   of one model, stored results of 1.2.0 are a second reference.
    %
    %   See also patworks.doe.designSpaceMC, testSupport.verifySpeedupReference
    properties (TestParameter)
        Mode = {'predictive', 'mean'}
    end

    methods (TestClassSetup)
        function source(t)
            root = fileparts(fileparts(mfilename('fullpath')));
            t.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test, TestTags = {'Unit', 'Native', 'DOE'})
        function blocksMatchTheOneShotDraws(t, Mode)
            % 41 x 41 grid points and 5000 simulations take three blocks.
            [schema, runs, y] = twoFactorStudy();
            model = patworks.doe.ResponseSurfaceModel(schema, runs, y(:, 1), Model="quadratic");
            specs = [95 97.6];
            ds = patworks.doe.designSpaceMC(model, specs, Mode=Mode, Seed=41);
            t.assertEqual(ds.NumSimulations, 5000);
            t.assertSize(ds.JointProbability, [41 41]);
            t.assertGreaterThan(ds.NumSimulations, 2*floor(32*2^20/(8*41^2)));
            expected = drawIndependent(model, ds, specs);
            verifySame(t, ds, expected, 1e-13);
            % The case is informative: probabilities span the unit interval.
            t.verifyLessThan(min(ds.JointProbability, [], 'all'), 0.05);
            t.verifyGreaterThan(max(ds.JointProbability, [], 'all'), 0.95);
        end

        function independentFallBackSharesTheJointMask(t)
            % Proportional responses have a singular residual covariance and
            % are drawn one after the other from the same stream.
            [schema, runs, y] = twoFactorStudy();
            model = patworks.doe.ResponseSurfaceModel(schema, runs, y(:, 1)*[1 2], Model="quadratic");
            specs = [95 97.6; 191 196];
            ds = t.verifyWarning(@() patworks.doe.designSpaceMC(model, specs, Seed=5), ...
                'patworks:doe:IndependentResponses');
            verifySame(t, ds, drawIndependent(model, ds, specs), 1e-13);
        end

        function jointBlocksMatchTheOneShotDraws(t, Mode)
            [schema, runs, y] = twoFactorStudy();
            model = patworks.doe.ResponseSurfaceModel(schema, runs, y, Model="quadratic");
            specs = [95 97.6; 0.9 1.6];
            ds = patworks.doe.designSpaceMC(model, specs, Mode=Mode, Seed=17);
            verifySame(t, ds, drawJointly(model, ds, specs), 1e-10);
            marginal = reshape(ds.MarginalProbability, [], 2);
            t.verifyLessThan(min(marginal, [], 1), [0.05 0.05]);
            t.verifyGreaterThan(max(marginal, [], 1), [0.95 0.95]);
        end

        function jointResponsesMatchRelease120(t)
            % Both modes: counts exactly, means and SDs to 1e-10.
            testSupport.verifySpeedupReference(t, "DesignSpace");
        end

        function fewSimulationsFitInOneBlock(t)
            % One factor, and fewer simulations than one block holds.
            schema = patworks.doe.FactorSchema("Temperature", Bounds=[0 10]);
            runs = table(linspace(0, 10, 12).', 'VariableNames', {'Temperature'});
            y = 5 + 0.4*runs.Temperature + 0.3*sin(2.3*(1:12).');
            model = patworks.doe.ResponseSurfaceModel(schema, runs, y);
            specs = [6 8.5];
            ds = patworks.doe.designSpaceMC(model, specs, GridSize=5, NumSimulations=100);
            t.verifySize(ds.JointProbability, [5 1]);
            verifySame(t, ds, drawIndependent(model, ds, specs), 1e-13);
        end
    end
end

function [schema, runs, y] = twoFactorStudy()
    % 5 x 5 factorial with a curved and a sloping response; the errors are
    % sums of sinusoids shared in part by both responses.
    schema = patworks.doe.FactorSchema(["Temperature", "Speed"], Bounds=[50 90; 100 300]);
    [temperature, speed] = meshgrid(linspace(50, 90, 5), linspace(100, 300, 5));
    runs = table(temperature(:), speed(:), 'VariableNames', {'Temperature', 'Speed'});
    k = (1:25).';
    shared = sin(2.7*k + 0.3);
    first = 97 - 0.012*(runs.Temperature - 70).^2 + 0.008*(runs.Speed - 200) ...
        + 0.25*shared + 0.15*sin(1.9*k.^2);
    second = 0.6 + 0.03*(runs.Temperature - 50) + 0.05*shared + 0.05*cos(4.1*k);
    y = [first, second];
end

function verifySame(t, ds, expected, tolerance)
    % Counts exactly, moments to rounding.
    B = ds.NumSimulations;
    t.verifyEqual(round(ds.MarginalProbability(:)*B), expected.MarginalCount(:), "marginal counts");
    t.verifyEqual(round(ds.JointProbability(:)*B), expected.JointCount, "joint counts");
    t.verifyEqual(ds.MeanPredictions, expected.Mean, "means", RelTol=tolerance);
    t.verifyEqual(ds.PredictionSD, expected.SD, "standard deviations", RelTol=tolerance);
end

function [stream, projection, center, B] = simulationSetUp(model, ds)
    B = ds.NumSimulations;
    stream = patworks.internal.mcStreams(ds.Seed, 1);
    X = patworks.doe.modelMatrix(model.Schema, ds.GridTable, Model=model.Model, Terms=model.Terms);
    projection = X*inverseRFactor(model);
    center = X*model.Coefficients;
end

function expected = drawIndependent(model, ds, specs)
    % The statements of 1.2.0 for one response, or several drawn separately.
    [stream, projection, center, B] = simulationSetUp(model, ds);
    [n, q] = size(center);
    draws = cell(1, q);
    for r = 1:q
        chiSquare = sum(randn(stream, model.DFE, B).^2, 1);
        sigma = sqrt((model.DFE*model.ResidualVariance(r))./max(chiSquare, realmin));
        Z = randn(stream, size(projection, 2), B);
        draws{r} = center(:, r) + (projection*Z).*sigma;
        if ds.Mode == "predictive"
            draws{r} = draws{r} + randn(stream, n, B).*sigma;
        end
    end
    expected = summarize(draws, specs);
end

function expected = drawJointly(model, ds, specs)
    % Two responses of one model: Sigma = K*K.' with K = L/A.', L the
    % Cholesky factor of the residual SSCP matrix and A the Bartlett factor
    % of a standard Wishart matrix with DFE degrees of freedom.
    [stream, projection, center, B] = simulationSetUp(model, ds);
    [n, q] = size(center);
    L = chol(model.Residuals.'*model.Residuals, 'lower');
    a11 = sqrt(sum(randn(stream, model.DFE, B).^2, 1));
    a22 = sqrt(sum(randn(stream, model.DFE - 1, B).^2, 1));
    a21 = randn(stream, 1, B);
    K = zeros(q, q, B);
    for b = 1:B
        K(:, :, b) = L/[a11(b) 0; a21(b) a22(b)].';
    end
    draws = {repmat(center(:, 1), 1, B), repmat(center(:, 2), 1, B)};
    for k = 1:q
        common = projection*randn(stream, size(projection, 2), B);
        if ds.Mode == "predictive"
            common = common + randn(stream, n, B);
        end
        for r = 1:q
            draws{r} = draws{r} + common.*reshape(K(r, k, :), 1, B);
        end
    end
    expected = summarize(draws, specs);
end

function expected = summarize(draws, specs)
    q = numel(draws);
    [n, B] = size(draws{1});
    expected = struct('MarginalCount', zeros(n, q), 'JointCount', zeros(n, 1), ...
        'Mean', zeros(n, q), 'SD', zeros(n, q));
    inAll = true(n, B);
    for r = 1:q
        inside = draws{r} >= specs(r, 1) & draws{r} <= specs(r, 2);
        inAll = inAll & inside;
        expected.MarginalCount(:, r) = sum(inside, 2);
        expected.Mean(:, r) = mean(draws{r}, 2);
        expected.SD(:, r) = std(draws{r}, 0, 2);
    end
    expected.JointCount = sum(inAll, 2);
end
