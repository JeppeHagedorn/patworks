classdef VariogramTest < matlab.unittest.TestCase
    %VariogramTest - Process variogram and sampling-error variances (theory of sampling)
    methods (TestClassSetup)
        function source(t)
            root = fileparts(fileparts(mfilename('fullpath')));
            t.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test, TestTags = {'Unit', 'Native', 'Monitoring'})
        function aTrendHasAParabolicVariogram(t)
            % a(q) = q: every pair j apart differs by j, so V(j) = j^2/2.
            r = patworks.monitoring.variogram((1:20).', Relative=false);
            lags = (1:10).';
            t.verifyEqual(r.Lag, lags);
            t.verifyEqual(r.V, lags.^2 / 2, AbsTol=1e-12);
            t.verifyEqual(r.NumPairs, 20 - lags);
            t.verifyEqual(r.LotMean, 10.5, AbsTol=1e-12);
            t.verifyEqual(r.Sill, 20 * 21 / 12, AbsTol=1e-12);     % variance of 1..20
            % Line through j^2/2 at j = 1..5 has intercept -3.5: set to zero.
            t.verifyEqual(r.Nugget, 0);
            t.verifyTrue(r.NuggetTruncated);
            t.verifyEqual(r.NuggetLags, 5);
            t.verifyEqual(r.Range, 9);                             % 81/2 is the first >= 35
            % The broken line through k^2/2 integrates to k^3/6 + k/12, which
            % gives w'(j) = (j^2 + 1)/12 and 2*w(j/2) - w'(j) = 1/12.
            t.verifyEqual(r.Stratified, (lags.^2 + 1) / 12, AbsTol=1e-11);
            t.verifyEqual(r.Systematic, ones(10, 1) / 12, AbsTol=1e-11);
            t.verifyEqual(r.Random, r.Sill);
            t.verifyFalse(r.Relative);
        end

        function anAlternatingSeriesAlternates(t)
            a = repmat([1; -1], 10, 1);
            r = patworks.monitoring.variogram(a, Relative=false);
            t.verifyEqual(r.V, repmat([2; 0], 5, 1), AbsTol=1e-12);
            t.verifyEqual(r.Sill, 20 / 19, AbsTol=1e-12);
            t.verifyEqual(r.Range, 1);
            % Line through 2 0 2 0 2 is flat at 1.2; through (1,2),(2,0) it meets lag 0 at 4.
            t.verifyEqual(r.Nugget, 1.2, AbsTol=1e-12);
            t.verifyFalse(r.NuggetTruncated);
            two = patworks.monitoring.variogram(a, Relative=false, NuggetLags=2);
            t.verifyEqual(two.Nugget, 4, AbsTol=1e-12);
            t.verifyEqual(two.NuggetLags, 2);
        end

        function relativeVariogramIsScaleInvariant(t)
            q = (1:40).';
            a = 5 + sin(q / 3) + 0.2 * cos(2.3 * q);
            relative = patworks.monitoring.variogram(a);
            scaled = patworks.monitoring.variogram(3 * a);
            absolute = patworks.monitoring.variogram(a, Relative=false);
            absoluteScaled = patworks.monitoring.variogram(3 * a, Relative=false);
            t.verifyTrue(relative.Relative);
            t.verifyEqual(scaled.V, relative.V, RelTol=1e-12);
            t.verifyEqual(absoluteScaled.V, 9 * absolute.V, RelTol=1e-12);
            t.verifyEqual(relative.V, absolute.V / mean(a)^2, RelTol=1e-12);
            t.verifyEqual(relative.Sill, var(a) / mean(a)^2, RelTol=1e-12);
            t.verifyEqual(absolute.Sill, var(a), RelTol=1e-12);
        end

        function incrementMassesWeightTheContributions(t)
            a = [2; 4; 6; 8; 3; 5];
            mass = [1; 2; 1; 2; 1; 2];
            r = patworks.monitoring.variogram(a, Mass=mass);
            lot = sum(mass .* a) / sum(mass);
            h = (a - lot) / lot .* mass / mean(mass);
            t.verifyEqual(r.LotMean, lot, AbsTol=1e-12);
            t.verifyEqual(r.Heterogeneity, h, AbsTol=1e-12);
            t.verifyEqual(sum(r.Heterogeneity), 0, AbsTol=1e-12);
            t.verifyEqual(r.V(1), sum(diff(h).^2) / (2 * 5), AbsTol=1e-12);
            t.verifyEqual(r.V(3), sum((h(4:6) - h(1:3)).^2) / (2 * 3), AbsTol=1e-12);
            equal = patworks.monitoring.variogram(a, Mass=7 * ones(6, 1));
            plain = patworks.monitoring.variogram(a);
            t.verifyEqual(equal.V, plain.V, AbsTol=1e-12);
        end

        function eachColumnIsOneSeriesAndARowIsASeries(t)
            q = (1:24).';
            A = [3 + sin(q), 10 + mod(q, 5)];
            both = patworks.monitoring.variogram(A, MaxLag=6);
            first = patworks.monitoring.variogram(A(:, 1), MaxLag=6);
            second = patworks.monitoring.variogram(A(:, 2).', MaxLag=6);
            t.verifySize(both.V, [6 2]);
            t.verifyEqual(both.V, [first.V second.V], AbsTol=1e-14);
            t.verifyEqual(both.Nugget, [first.Nugget second.Nugget], AbsTol=1e-14);
            t.verifyEqual(both.Sill, [first.Sill second.Sill], AbsTol=1e-14);
            t.verifyEqual(both.Systematic, [first.Systematic second.Systematic], AbsTol=1e-14);
            t.verifyEqual(both.Range, [first.Range second.Range]);
            t.verifySize(second.Heterogeneity, [24 1]);
        end

        function errorVariancesMatchNumericalIntegration(t)
            q = (1:30).';
            a = 2 * sin(q / 4) + 0.5 * cos(1.9 * q) + 0.1 * q;
            r = patworks.monitoring.variogram(a, Relative=false, MaxLag=8);
            nodes = [r.Nugget; r.V];
            V = @(lag) interp1(0:8, nodes, lag);
            S = @(lag) arrayfun(@(u) integral(V, 0, u, AbsTol=1e-12, RelTol=1e-10), lag);
            % The reference is nested adaptive quadrature of a broken line
            % (requested RelTol 1e-8; the difference in Systematic amplifies
            % its error up to 8 times here), so RelTol=1e-5 is the accuracy
            % of the reference with a margin, not that of variogram.
            for j = [3 4 7]
                w = @(lag) S(lag) ./ lag;
                wPrime = 2 / j^2 * integral(S, 0, j, AbsTol=1e-10, RelTol=1e-8);
                t.verifyEqual(r.Stratified(j), wPrime, RelTol=1e-5);
                t.verifyEqual(r.Systematic(j), 2 * w(j / 2) - wPrime, RelTol=1e-5);
            end
        end

        function incrementsAndSpacingScaleTheOutputs(t)
            r = patworks.monitoring.variogram((1:20).', Relative=false, ...
                NumIncrements=4, Spacing=0.5);
            t.verifyEqual(r.Systematic, ones(10, 1) / 48, AbsTol=1e-11);
            t.verifyEqual(r.Stratified, ((1:10).'.^2 + 1) / 48, AbsTol=1e-11);
            t.verifyEqual(r.Random, 35 / 4, AbsTol=1e-12);
            t.verifyEqual(r.Distance, 0.5 * (1:10).');
            t.verifyEqual(r.Range, 4.5);
            t.verifyEqual([r.NumIncrements r.Spacing], [4 0.5]);
        end

        function maxLagBoundsTheLagsAndTheNuggetFit(t)
            a = (1:12).' + [0; 1; 0; 1; 0; 1; 0; 1; 0; 1; 0; 1];
            r = patworks.monitoring.variogram(a, MaxLag=4);
            t.verifySize(r.V, [4 1]);
            t.verifyEqual(r.NuggetLags, 4);
            full = patworks.monitoring.variogram(a, MaxLag=11);
            t.verifyEqual(full.NumPairs(end), 1);
            t.verifyEqual(full.V(1:4), r.V, AbsTol=1e-14);
            t.verifyError(@() patworks.monitoring.variogram(a, MaxLag=12), ...
                'patworks:monitoring:VariogramMaxLag');
            t.verifyError(@() patworks.monitoring.variogram(a, MaxLag=1), ...
                'patworks:monitoring:VariogramMaxLag');
        end

        function aConstantSeriesHasNoStructure(t)
            r = patworks.monitoring.variogram(3 * ones(8, 1));
            t.verifyEqual(r.V, zeros(4, 1));
            t.verifyEqual([r.Nugget r.Sill], [0 0]);
            t.verifyFalse(r.NuggetTruncated);
            t.verifyTrue(isnan(r.Range));
            t.verifyEqual(r.Systematic, zeros(4, 1));
        end

        function invalidInputsAreRejected(t)
            t.verifyError(@() patworks.monitoring.variogram([1 2 3]), ...
                'patworks:monitoring:VariogramLength');
            t.verifyError(@() patworks.monitoring.variogram([-1; 1; -1; 1]), ...
                'patworks:monitoring:VariogramZeroMean');
            t.verifyError(@() patworks.monitoring.variogram((1:6).', Mass=[1 2 3]), ...
                'patworks:monitoring:VariogramMass');
            t.verifyError(@() patworks.monitoring.variogram(ones(4, 2, 2)), ...
                'patworks:monitoring:VariogramInput');
            t.verifyError(@() patworks.monitoring.variogram([1; NaN; 3; 4]), ...
                'MATLAB:validators:mustBeFinite');
        end
    end
end
