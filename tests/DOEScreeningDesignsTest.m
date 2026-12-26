classdef DOEScreeningDesignsTest < matlab.unittest.TestCase
    %DOEScreeningDesignsTest - Check the generators of the screening designs
    %   Definitive screening designs are checked against exact matrix
    %   identities, the closed forms of their correlations and runs from an
    %   independent Python implementation
    %   (tests/fixtures/make_doe_screening_fixture.py). Plackett-Burman
    %   designs are checked against their orthogonality, printed first rows
    %   and alias coefficients that were counted in integer arithmetic.
    properties (Constant)
        ConferenceOrders = [6 8 10 12 14 16 18 20 24 26 28 30 32 38 40 42 44 48 50]
    end
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function conferenceMatrices(testCase)
            for m = testCase.ConferenceOrders
                C = patworks.doe.internal.conferenceMatrix(m);
                testCase.verifyEqual(C.'*C, (m-1)*eye(m), sprintf('Order %d', m));
                testCase.verifyEqual(abs(C), ones(m) - eye(m), sprintf('Order %d', m));
            end
        end
        function definitiveRunsMatchTheReference(testCase)
            path = fullfile(fileparts(mfilename('fullpath')), 'fixtures', ...
                'doe_screening_reference.json');
            cases = jsondecode(fileread(path)).Screening;
            testCase.assertNumElements(cases, 9);
            for k = 1:numel(cases)
                isCategorical = reshape(cases(k).Categorical, 1, []) == 1;
                [runs, order] = patworks.doe.internal.definitiveScreening( ...
                    cases(k).NumFactors, cases(k).FakeFactors, isCategorical);
                testCase.verifyEqual(order, cases(k).Order, sprintf('Case %d', k));
                testCase.verifyEqual(runs, cases(k).Runs, sprintf('Case %d', k));
            end
        end
        function sixFactorsHaveTheClosedFormRuns(testCase)
            % Squares modulo 5 are 1 and 4: row i+1 of the conference matrix
            % is 1, then 0 at i, +1 at its two neighbors and -1 elsewhere.
            C = [0 1 1 1 1 1; 1 0 1 -1 -1 1; 1 1 0 1 -1 -1; ...
                1 -1 1 0 1 -1; 1 -1 -1 1 0 1; 1 1 -1 -1 1 0];
            [runs, order] = patworks.doe.internal.definitiveScreening(6, 0, false(1, 6));
            testCase.verifyEqual(order, 6);
            testCase.verifyEqual(runs(1:2:11, :), C);
            testCase.verifyEqual(runs(2:2:12, :), -C);
            testCase.verifyEqual(runs(13, :), zeros(1, 6));
            % A stored -0 would be printed as "-0" in run sheets.
            testCase.verifyEqual(1./runs(runs == 0), Inf(18, 1));
        end
        function fakeFactorsAndOddCounts(testCase)
            % Factors, fake factors, order, runs. 22, 34, 36 and 46 are skipped.
            expected = [4 2 6 13; 5 2 8 17; 6 2 8 17; 7 2 10 21; 7 0 8 17; ...
                3 0 6 13; 21 0 24 49; 33 0 38 77; 45 0 48 97; 48 2 50 101];
            for row = expected.'
                [runs, order] = patworks.doe.internal.definitiveScreening( ...
                    row(1), row(2), false(1, row(1)));
                testCase.verifyEqual([order, size(runs)], [row(3) row(4) row(1)]);
            end
        end
        function mainEffectsAreOrthogonal(testCase)
            for m = testCase.ConferenceOrders
                runs = patworks.doe.internal.definitiveScreening(m, 0, false(1, m));
                X = [ones(2*m + 1, 1), runs];
                testCase.verifyEqual(X.'*X, diag([2*m + 1, repmat(2*(m-1), 1, m)]), ...
                    sprintf('Order %d', m));
                % 1/(-0) is -Inf: no zero is stored as -0, in any order.
                testCase.verifyEqual(1./runs(runs == 0), Inf(3*m, 1), ...
                    sprintf('Order %d', m));
            end
        end
        function mainEffectsClearOfSecondOrder(testCase)
            % Exact zeros, also when categorical columns have no 0.
            for m = [6 8 10 16]
                for categorical = {[], m-1, [1 2 3], 2:m-1}
                    runs = patworks.doe.internal.definitiveScreening( ...
                        m - 1, 0, ismember(1:m-1, categorical{1}));
                    for i = 1:m-1
                        testCase.verifyEqual(runs.'*(runs(:, i).*runs(:, i:end)), ...
                            zeros(m - 1, m - i), sprintf('Order %d, factor %d', m, i));
                    end
                end
            end
        end
        function quadraticCorrelationClosedForm(testCase)
            % One center run, all columns in use: every pair of squares has
            % the first correlation; a square and the product of two other
            % factors have the second in absolute value.
            for m = testCase.ConferenceOrders(testCase.ConferenceOrders <= 32)
                runs = patworks.doe.internal.definitiveScreening(m, 0, false(1, m));
                squares = corrcoef(runs.^2);
                testCase.verifyEqual(squares(~eye(m)), ...
                    repmat(1/3 - 1/(m-1), m*(m-1), 1), 'AbsTol', 1e-12, sprintf('Order %d', m));
                pairs = nchoosek(1:m, 2);
                mixed = corrcoef([runs.^2, runs(:, pairs(:, 1)).*runs(:, pairs(:, 2))]);
                mixed = abs(mixed(1:m, m+1:end));
                other = (1:m).' ~= pairs(:, 1).' & (1:m).' ~= pairs(:, 2).';
                testCase.verifyEqual(mixed(other), ...
                    repmat(sqrt((2*m + 1)/(3*(m-1)*(m-2))), nnz(other), 1), ...
                    'AbsTol', 1e-12, sprintf('Order %d', m));
            end
        end
        function anyThreeFactorsSupportAQuadratic(testCase)
            for fake = [0 2]                 % orders 6 and 8
                runs = patworks.doe.internal.definitiveScreening(6, fake, false(1, 6));
                for subset = nchoosek(1:6, 3).'
                    x = runs(:, subset);
                    X = [ones(size(x, 1), 1), x, x.^2, x(:, [1 1 2]).*x(:, [2 3 3])];
                    testCase.verifyEqual(rank(X), 10, mat2str(subset.'));
                end
            end
        end
        function categoricalColumnsHaveTwoLevels(testCase)
            isCategorical = logical([0 1 0 0 1 1 0]);
            [runs, order] = patworks.doe.internal.definitiveScreening(7, 0, isCategorical);
            testCase.verifyEqual([order, size(runs)], [8 18 7]);
            testCase.verifyEqual(runs(2:2:end, :), -runs(1:2:end, :));
            testCase.verifyEqual(abs(runs(:, isCategorical)), ones(18, 3));
            testCase.verifyEqual(sum(runs == 1), [7 9 7 7 9 9 7]);
            % Continuous factors: 0 in their own pair and in the last pair.
            testCase.verifyEqual(sum(runs == 0), [4 0 4 4 0 0 4]);
            testCase.verifyEqual(runs(17:18, ~isCategorical), zeros(2, 4));
            % The other entries are those of the design without categories.
            plain = patworks.doe.internal.definitiveScreening(7, 0, false(1, 7));
            filled = plain(1:16, :) == 0;
            changed = runs(1:16, :) ~= plain(1:16, :);
            testCase.verifyEqual(changed, filled & isCategorical);
        end
        function categoricalPairFollowsTheCorrelationFormula(testCase)
            % Two runs with all continuous factors at 0 (r = 2) in N = 2m+r:
            % (2(m-2)-4(m-1)^2/N)/(2(m-1)-4(m-1)^2/N), 5/14 for m = 8 and
            % 7/18 for m = 10.
            runs = patworks.doe.internal.definitiveScreening(6, 2, (1:6) == 6);
            squares = corrcoef(runs(:, 1:5).^2);
            testCase.verifyEqual(squares(~eye(5)), repmat(5/14, 20, 1), 'AbsTol', 1e-12);
            runs = patworks.doe.internal.definitiveScreening(8, 2, (1:8) >= 7);
            squares = corrcoef(runs(:, 1:6).^2);
            testCase.verifyEqual(squares(~eye(6)), repmat(7/18, 30, 1), 'AbsTol', 1e-12);
        end
        function plackettBurmanIsOrthogonal(testCase)
            for N = 8:4:48
                runs = patworks.doe.internal.plackettBurman(N);
                testCase.verifyEqual(abs(runs), ones(N, N-1), sprintf('%d runs', N));
                X = [ones(N, 1), runs];
                testCase.verifyEqual(X.'*X, N*eye(N), sprintf('%d runs', N));
            end
        end
        function printedFirstRows(testCase)
            % Plackett and Burman (1946).
            for printed = ["+++-+--", "++-+++---+-", "++--++++-+-+----++-", ...
                    "+++++-+-++--++--+-+----", "-+-+++---+++++-+++--+----+-+-++--+-"]
                N = strlength(printed) + 1;
                runs = patworks.doe.internal.plackettBurman(N);
                testCase.verifyEqual(runs(1, :), 2*(char(printed) == '+') - 1, printed);
                % Cyclic: each next row is shifted one place to the right.
                testCase.verifyEqual(runs(2:N-1, [2:N-1, 1]), runs(1:N-2, :), printed);
                testCase.verifyEqual(runs(N, :), -ones(1, N-1), printed);
            end
        end
        function largestAliasCoefficients(testCase)
            % N times the largest coefficient of a two-factor interaction in
            % the expectation of a main effect, all N-1 columns in use.
            sizes = 8:4:48;
            expected = [8 4 16 12 8 12 8 12 40 12 16];
            for k = 1:numel(sizes)
                runs = patworks.doe.internal.plackettBurman(sizes(k));
                testCase.verifyEqual(largestAlias(runs), expected(k), ...
                    sprintf('%d runs', sizes(k)));
            end
            % 40 runs: full aliasing needs the last column.
            runs = patworks.doe.internal.plackettBurman(40);
            testCase.verifyEqual(largestAlias(runs(:, 1:38)), 24);
        end
    end
end
function largest = largestAlias(runs)
    % Largest |x_j'*(x_k.*x_l)| over factors j and pairs k < l. For j = k the
    % product is x_l, whose sum is 0.
    largest = 0;
    for k = 1:size(runs, 2) - 1
        products = runs.'*(runs(:, k).*runs(:, k+1:end));
        largest = max(largest, max(abs(products), [], 'all'));
    end
end
