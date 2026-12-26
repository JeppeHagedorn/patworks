classdef BayesianCLSNoiseTest < matlab.unittest.TestCase
    %BayesianCLSNoiseTest - Noise variance of patworks.regression.bayesianCLS
    %   The noise variance is a scaled inverse chi-square variable given the
    %   data ("unconstrained") or given the concentrations (the Metropolis
    %   samplers). The draws are compared with Student t quantiles and
    %   NoiseSigmaMean with its closed form, computed in the test from the
    %   residuals and from a product formula for the gamma ratio.

    properties (TestParameter)
        Channels = struct('FiveDegrees', 4, 'ManyDegrees', 600)
        Constraint = struct('Nonnegative', "nonnegative", 'Simplex', "simplex")
        SampledConstraint = struct('Unconstrained', "unconstrained", ...
            'Nonnegative', "nonnegative", 'Simplex', "simplex")
        PriorPrecision = struct('NoPrior', 0, 'Shrinkage', 3)
        ShortOrLong = struct('Short', 4, 'Long', 41)
    end

    methods (TestClassSetup)
        function addRepository(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end

    methods (Test, TestTags = {'Stochastic'})
        function unconstrainedDrawsFollowStudentT(testCase, Channels)
            % One pure spectrum: (C - MAP)/scale is Student t with
            % P - K + 2 degrees of freedom and scale^2 = (2*s0^2 +
            % rss)/dof/(S*S'). The draws are independent, so an empirical
            % quantile has standard error sqrt(p*(1-p)/N)/density. With 5
            % degrees of freedom a count off by one moves the 0.975
            % quantile by more than 10 standard errors.
            P = Channels;
            [X, S] = BayesianCLSNoiseTest.mixtures(P, 1);
            x = X(1, :);
            result = patworks.regression.bayesianCLS(x, S, Constraint="unconstrained", ...
                NumDraws=50000, NumChains=4, KeepDraws=true, ...
                Seed=testSupport.seed(4201), NJobs=1);

            gram = S*S.';
            center = (S*x.')/gram;
            rss = sum((x - center*S).^2);
            dof = P - 1 + 2;
            scale = sqrt((2*rss/(P - 1) + rss)/dof/gram);
            standardized = sort((result.Draws - center)/scale);
            numDraws = numel(standardized);
            testCase.assertEqual(numDraws, 200000);

            probability = [0.025; 0.25; 0.5; 0.75; 0.975];
            [expected, density] = BayesianCLSNoiseTest.studentT(probability, dof);
            observed = standardized(round(probability*numDraws));
            standardError = sqrt(probability.*(1 - probability)/numDraws)./density;
            testCase.verifyLessThan(abs(observed - expected)./standardError, 4.5);
            testCase.verifyEqual(result.MAP, center, RelTol=1e-10);
        end
    end

    methods (Test)
        function unconstrainedNoiseMeanIsExact(testCase, PriorPrecision)
            % sigma^2 = (2*s0^2 + rss)/chi-square(dof) with C integrated
            % out, where rss is the penalised residual sum of squares at its
            % minimum. A linear baseline costs two channels; its residuals
            % come from a fit of the pure spectra and the baseline together.
            K = 3;
            lambda = PriorPrecision;
            [X, S] = BayesianCLSNoiseTest.mixtures(60, K);
            P = size(X, 2);
            line = linspace(-1, 1, P);
            drifting = X + [0.3; -0.2] + [0.1; 0.4]*line;

            for baseline = [false true]
                if baseline
                    order = 1;
                    spectra = drifting;
                    basis = orth([ones(P, 1), line.']);
                    residualMaker = eye(P) - basis*basis.';
                else
                    order = -1;
                    spectra = X;
                    residualMaker = eye(P);
                end
                channels = P - order - 1;
                settings = {'Constraint', "unconstrained", 'BaselineOrder', order, ...
                    'PriorPrecision', lambda, 'NumDraws', 100, 'NumChains', 2, 'NJobs', 1};
                result = patworks.regression.bayesianCLS(spectra, S, settings{:}, 'Seed', 3);
                other = patworks.regression.bayesianCLS(spectra, S, settings{:}, 'Seed', 4);

                pure = S*residualMaker;
                data = spectra*residualMaker;
                augmented = [pure, sqrt(lambda)*eye(K)];
                C = [data, zeros(size(data, 1), K)]/augmented;     % ridge fit by QR
                rss = sum((data - C*pure).^2, 2);
                dof = channels - K + 2 + K*(lambda > 0);
                scale = 2*rss/(channels - K) + rss + lambda*sum(C.^2, 2);
                expected = sqrt(scale)*BayesianCLSNoiseTest.inverseRootMean(dof);

                testCase.verifyEqual(result.MAP, C, AbsTol=1e-8);
                testCase.verifyEqual(result.NoiseSigmaMean, expected, RelTol=1e-8);
                testCase.verifyEqual(other.NoiseSigmaMean, result.NoiseSigmaMean);
                testCase.verifyNotEqual(other.PosteriorMean, result.PosteriorMean);
            end
        end

        function metropolisNoiseMeanIsTheConditionalExpectation(testCase, ...
                Constraint, PriorPrecision, ShortOrLong)
            % Given C, sigma^2 = (2*s0^2 + rss(C))/chi-square(nu), so
            % NoiseSigmaMean is the mean over the returned draws of the
            % conditional mean of sigma. With 4 channels nu is 6 (8 for
            % "nonnegative" with the shrinkage prior), where the lower
            % bound of 1 on the chi-square draw used up to 1.2.0 made it
            % 0.7% (0.07%) too small.
            P = ShortOrLong;
            K = 2;
            lambda = PriorPrecision;
            [X, S] = BayesianCLSNoiseTest.mixtures(P, K);
            result = patworks.regression.bayesianCLS(X, S, Constraint=Constraint, ...
                PriorPrecision=lambda, NumDraws=300, NumWarmup=100, NumChains=2, ...
                KeepDraws=true, Seed=17, NJobs=1);

            gram = S*S.' + lambda*eye(K);
            nu = P + 2;
            if Constraint == "nonnegative"
                nu = nu + K*(lambda > 0);
            end
            expected = zeros(size(X, 1), 1);
            for sample = 1:size(X, 1)
                x = X(sample, :);
                start = (gram + 1e-10*trace(gram)/K*eye(K)) \ (S*x.');   % the sampler's start
                if Constraint == "simplex"
                    % Closest point of the line c1 + c2 = 1, then of the segment
                    first = min(max((1 + start(1) - start(2))/2, 0), 1);
                    start = [first; 1 - first];
                    priorResidual = sum((x - start.'*S).^2) + lambda*sum(start.^2);
                else
                    start = max(start, 1e-6);
                    priorResidual = sum((x - start.'*S).^2);
                end
                draws = result.Draws(:, :, sample);
                rss = sum((x - draws*S).^2, 2) + lambda*sum(draws.^2, 2);
                expected(sample) = mean(sqrt(2*priorResidual/(P - K) + rss)) * ...
                    BayesianCLSNoiseTest.inverseRootMean(nu);
            end
            testCase.verifySize(result.Draws, [600, K, size(X, 1)]);
            testCase.verifyEqual(result.NoiseSigmaMean, expected, RelTol=1e-10);
        end

        function oneComponentSimplexIsUnchanged(testCase)
            % One pure spectrum under closure: the fraction is 1, nothing is
            % sampled and NoiseSigmaMean is the residual standard deviation
            % with 2 degrees of freedom fewer than the channels left by the
            % baseline, not the posterior mean of the sampled cases.
            P = 40;
            [X, S] = BayesianCLSNoiseTest.mixtures(P, 1);
            residual = X - S;
            plain = patworks.regression.bayesianCLS(X, S, NJobs=1);
            offset = patworks.regression.bayesianCLS(X, S, BaselineOrder=0, NJobs=1);

            testCase.verifyEqual(plain.PosteriorMean, ones(2, 1));
            testCase.verifyEqual(plain.NoiseSigmaMean, ...
                sqrt(sum(residual.^2, 2)/(P - 2)), RelTol=1e-12);
            testCase.verifyEqual(offset.NoiseSigmaMean, ...
                sqrt(sum((residual - mean(residual, 2)).^2, 2)/(P - 3)), RelTol=1e-12);
        end

        function seedRepeatsAndCallerStreamIsKept(testCase, SampledConstraint)
            [X, S] = BayesianCLSNoiseTest.mixtures(30, 3);
            settings = {'Constraint', SampledConstraint, 'NumDraws', 60, 'NumWarmup', 50, ...
                'NumChains', 2, 'KeepDraws', true, 'NJobs', 1};
            stream = RandStream.getGlobalStream();
            state = stream.State;
            first = patworks.regression.bayesianCLS(X, S, settings{:}, 'Seed', 21);
            again = patworks.regression.bayesianCLS(X, S, settings{:}, 'Seed', 21);
            other = patworks.regression.bayesianCLS(X, S, settings{:}, 'Seed', 22);

            current = RandStream.getGlobalStream();
            testCase.verifyEqual(current.State, state);
            testCase.verifyEqual(again.Draws, first.Draws);
            testCase.verifyEqual(again.NoiseSigmaMean, first.NoiseSigmaMean);
            testCase.verifyNotEqual(other.Draws, first.Draws);
        end
    end

    methods (Static, Access = private)
        function [X, S] = mixtures(P, K)
            % Two mixtures of K overlapping bands with a deterministic
            % disturbance of a few percent; the second is mostly the last
            % component.
            position = linspace(0, 1, P);
            center = (1:K).'/(K + 1);
            S = exp(-((position - center)/0.25).^2);
            fractions = {1, [0.6 0.4], [0.5 0.3 0.2]};
            first = fractions{K};
            channel = 1:P;
            X = [first*S + 0.05*sin(3.1*channel + 0.4); ...
                fliplr(first.^3/sum(first.^3))*S + 0.06*cos(11.3*channel)];
        end

        function value = inverseRootMean(nu)
            % E[1/sqrt(w)] for w ~ chi-square(nu), nu an integer above 1:
            % r(nu) = Gamma((nu-1)/2)/Gamma(nu/2) starts at r(2) = sqrt(pi)
            % or r(3) = 2/sqrt(pi) and r(n+2) = r(n)*(n-1)/n.
            lowest = 2 + mod(nu, 2);
            if lowest == 2
                ratio = sqrt(pi);
            else
                ratio = 2/sqrt(pi);
            end
            for n = lowest:2:nu - 2
                ratio = ratio*(n - 1)/n;
            end
            value = ratio/sqrt(2);
        end

        function [value, density] = studentT(probability, nu)
            % Quantile and density of Student t from the beta distribution
            x = betaincinv(2*min(probability, 1 - probability), nu/2, 0.5);
            value = sign(probability - 0.5).*sqrt(nu*(1 - x)./x);
            density = exp(gammaln((nu + 1)/2) - gammaln(nu/2))/sqrt(nu*pi) * ...
                (1 + value.^2/nu).^(-(nu + 1)/2);
        end
    end
end
