classdef DOEResponseSurfaceDesignsTest < matlab.unittest.TestCase
    %DOEResponseSurfaceDesignsTest - Check the native composite and Box-Behnken runs
    %   Expected values come from the papers (Box & Behnken 1960, Tables 4, 5c
    %   and 6; Box & Hunter 1957), from closed forms, or from the independent
    %   Python fixture read by doetest.classicReference.
    properties (TestParameter)
        CompositeSize = {2, 3, 4, 5, 6}
        BehnkenSize = {3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 16}
        TabulatedSize = {3, 4, 5, 6, 7, 9, 10, 11, 12, 16}
    end
    properties
        Reference
    end
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(mfilename('fullpath'))));
            testCase.Reference = doetest.classicReference();
        end
    end
    methods (Test)
        function facedCompositeHasTheClosedFormRows(testCase)
            expected = [-1 -1 -1; -1 -1 1; -1 1 -1; -1 1 1; ...
                1 -1 -1; 1 -1 1; 1 1 -1; 1 1 1; ...
                -1 0 0; 1 0 0; 0 -1 0; 0 1 0; 0 0 -1; 0 0 1];
            testCase.verifyEqual(patworks.doe.internal.centralComposite(3), expected);
            testCase.verifyEqual(patworks.doe.internal.centralComposite(3, "faced"), expected);
        end
        function facedCompositeEqualsTheReference(testCase, CompositeSize)
            entry = entryFor(testCase.Reference.CentralComposite, CompositeSize);
            testCase.verifyEqual(patworks.doe.internal.centralComposite(CompositeSize), entry.Values);
        end
        function facedCompositeMomentsAndRank(testCase, CompositeSize)
            p = CompositeSize;
            values = patworks.doe.internal.centralComposite(p);
            testCase.verifySize(values, [2^p + 2*p, p]);
            testCase.verifyEqual(max(abs(values), [], 'all'), 1);
            testCase.verifyEqual(sum(values.^2, 1), repmat(2^p + 2, 1, p));
            M = quadraticMatrix(values);
            testCase.verifySize(M, [2^p + 2*p, (p + 1)*(p + 2)/2]);
            testCase.verifyEqual(rank(M), size(M, 2), "Estimable without a center run");
            verifyUncorrelated(testCase, M, p);
        end
        function inscribedCompositeIsRotatableInsideTheBounds(testCase, CompositeSize)
            p = CompositeSize;
            values = patworks.doe.internal.centralComposite(p, "inscribed");
            faced = patworks.doe.internal.centralComposite(p);
            cube = 1:2^p;
            testCase.verifyEqual(values(cube, :), faced(cube, :)/2^(p/4), AbsTol=1e-15);
            testCase.verifyEqual(values(2^p+1:end, :), faced(2^p+1:end, :));
            testCase.verifyEqual(max(abs(values), [], 'all'), 1);
            % Rotatable (Box & Hunter 1957): sum(x_i^4) = 3*sum(x_i^2*x_j^2).
            % Here the mixed sums are 2^p/alpha^4 = 1 and the pure ones 1 + 2.
            testCase.verifyEqual((values.^2).'*(values.^2), ones(p) + 2*eye(p), AbsTol=1e-12);
        end
        function inscribedNeedsACenterRunForTwoAndFourFactors(testCase)
            % The factorial radius sqrt(p)/2^(p/4) is 1 for p = 2 and 4, so
            % every run lies on the unit sphere. For 3, 5 and 6 it does not.
            for p = 2:6
                values = patworks.doe.internal.centralComposite(p, "inscribed");
                terms = (p + 1)*(p + 2)/2;
                onSphere = any(p == [2 4]);
                if onSphere
                    testCase.verifyEqual(sum(values.^2, 2), ones(2^p + 2*p, 1), AbsTol=1e-14);
                end
                testCase.verifyEqual(rank(quadraticMatrix(values)), terms - double(onSphere), ...
                    p + " factors without a center run");
                testCase.verifyEqual(rank(quadraticMatrix([values; zeros(1, p)])), terms, ...
                    p + " factors with one center run");
            end
        end
        function inscribedOnAxialBoundsIsTheCircumscribedDesign(testCase)
            % Bounds at center +- alpha*h put the factorial at +-h and the
            % axial runs at +-alpha*h in physical units.
            center = [50 6 3]; h = [10 1 0.5]; alpha = 8^(1/4);
            schema = patworks.doe.FactorSchema(["Temperature", "pH", "Flow"], ...
                Bounds=[center - alpha*h; center + alpha*h].');
            values = patworks.doe.internal.centralComposite(3, "inscribed");
            physical = schema.decode(array2table(values, VariableNames=cellstr(schema.Names)));
            faced = patworks.doe.internal.centralComposite(3);
            expected = center + [faced(1:8, :); alpha*faced(9:14, :)].*h;
            testCase.verifyEqual(physical{:, :}, expected, AbsTol=1e-12);
        end
        function boxBehnkenRunCountsEqualTable4(testCase)
            % Table 4 of the paper without its center points; 2k(k-1) for 8 and 13.
            sizes = [3 4 5 6 7 9 10 11 12 16 8 13];
            counts = [12 24 40 48 56 120 160 176 192 384 112 312];
            for index = 1:numel(sizes)
                k = sizes(index);
                testCase.verifySize(patworks.doe.internal.boxBehnken(k), [counts(index), k]);
                [blocks, halfFraction] = patworks.doe.internal.boxBehnkenBlocks(k);
                testCase.verifyEqual(size(blocks, 1)*2^(size(blocks, 2) - double(halfFraction)), ...
                    counts(index), "Run count from the block table, " + k + " factors");
            end
        end
        function boxBehnkenEqualsTheReference(testCase, BehnkenSize)
            entry = entryFor(testCase.Reference.BoxBehnken, BehnkenSize);
            testCase.verifyEqual(patworks.doe.internal.boxBehnken(BehnkenSize), entry.Values);
            testCase.verifyEqual(patworks.doe.internal.boxBehnkenBlocks(BehnkenSize), entry.Blocks);
        end
        function threeFactorBoxBehnkenHasTheClosedFormRows(testCase)
            testCase.verifyEqual(patworks.doe.internal.boxBehnken(3), ...
                [-1 -1 0; -1 1 0; 1 -1 0; 1 1 0; ...
                -1 0 -1; -1 0 1; 1 0 -1; 1 0 1; ...
                0 -1 -1; 0 -1 1; 0 1 -1; 0 1 1]);
        end
        function runsMoveOneBlockAndLevelsAreBalanced(testCase, TabulatedSize)
            k = TabulatedSize;
            sizes = [3 4 5 6 7 9 10 11 12 16];
            moving = [2 2 2 3 3 3 4 5 4 4];             % s of Table 4
            replicates = [4 6 8 12 12 20 32 40 32 48];  % runs at -1, and at +1, per factor
            values = patworks.doe.internal.boxBehnken(k);
            n = size(values, 1);
            testCase.verifyEqual(sum(values ~= 0, 2), repmat(moving(sizes == k), n, 1));
            testCase.verifyEqual(sum(values == 1, 1), repmat(replicates(sizes == k), 1, k));
            testCase.verifyEqual(sum(values == -1, 1), repmat(replicates(sizes == k), 1, k));
        end
        function linearAndInteractionEstimatesAreUncorrelated(testCase, TabulatedSize)
            M = quadraticMatrix(patworks.doe.internal.boxBehnken(TabulatedSize));
            verifyUncorrelated(testCase, M, TabulatedSize);
        end
        function varianceOfEstimatesEqualsTable5c(testCase, TabulatedSize)
            k = TabulatedSize;
            entry = entryFor(testCase.Reference.BoxBehnken, k);
            M = quadraticMatrix([patworks.doe.internal.boxBehnken(k); zeros(entry.CenterPoints, k)]);
            q = size(M, 2);
            testCase.assertEqual(rank(M), (k + 1)*(k + 2)/2);
            V = (M.'*M)\eye(q);
            variance = diag(V);
            linear = 2:k+1; square = q-k+1:q; interaction = k+2:q-k;
            tolerance = {'AbsTol', 1e-12};
            testCase.verifyEqual(variance(1), entry.VarianceIntercept, tolerance{:});
            testCase.verifyEqual(variance(linear), repmat(entry.VarianceLinear, k, 1), tolerance{:});
            testCase.verifyEqual(reshape(uniquetol(variance(interaction), 1e-9), [], 1), ...
                entry.VarianceInteraction, tolerance{:});
            testCase.verifyEqual(variance(square), repmat(entry.VarianceQuadratic, k, 1), tolerance{:});
            squares = V(square, square);
            covariance = squares(tril(true(k), -1));
            testCase.verifyEqual(reshape(uniquetol(covariance, 1e-9), [], 1), ...
                entry.CovarianceQuadratic, tolerance{:});
            % b0 is the center mean and b_ii holds -(center mean)/s.
            testCase.verifyEqual(V(1, square), ...
                repmat(-1/(entry.BlockSize*entry.CenterPoints), 1, k), tolerance{:});
        end
        function quadraticModelNeedsACenterPoint(testCase)
            for k = [3 7 11]
                values = patworks.doe.internal.boxBehnken(k);
                terms = (k + 1)*(k + 2)/2;
                testCase.verifyEqual(rank(quadraticMatrix(values)), terms - 1, ...
                    k + " factors without a center run");
                testCase.verifyEqual(rank(quadraticMatrix([values; zeros(1, k)])), terms, ...
                    k + " factors with one center run");
            end
        end
        function fourAndSevenFactorDesignsAreRotatable(testCase)
            % The paper names designs 2 and 5 rotatable: the prediction
            % variance is the same everywhere on a sphere. Design 1 is not.
            testCase.verifyLessThan(varianceSpread(4, 3), 1e-10);
            testCase.verifyLessThan(varianceSpread(7, 6), 1e-10);
            testCase.verifyGreaterThan(varianceSpread(3, 3), 0.05);
        end
        function publishedExampleGivesThePrintedCoefficients(testCase)
            % Box & Behnken (1960), Table 6: design 2 with three center points.
            example = testCase.Reference.BoxBehnkenExample;
            native = [patworks.doe.internal.boxBehnken(4); zeros(3, 4)];
            testCase.verifyEqual(sortrows(example.Values), sortrows(native));
            [schema, runs] = codedRuns(example.Values);
            model = patworks.doe.fitResponseSurface(schema, runs, example.Y, Model="quadratic");
            testCase.verifyEqual(model.Coefficients, example.Coefficients, ...
                AbsTol=example.CoefficientTolerance);
            testCase.verifyEqual(sum(model.Residuals.^2), example.ResidualSumOfSquares, AbsTol=0.01);
        end
        function elevenFactorBlocksAreHalfFractions(testCase)
            [blocks, halfFraction] = patworks.doe.internal.boxBehnkenBlocks(11);
            testCase.verifySize(blocks, [11 5]);
            testCase.verifyTrue(halfFraction);
            values = patworks.doe.internal.boxBehnken(11);
            for b = 1:11
                runs = values((b-1)*16 + (1:16), blocks(b, :));
                testCase.verifyEqual(prod(runs, 2), ones(16, 1));
                testCase.verifySize(unique(runs, 'rows'), [16 5]);
            end
        end
        function sizesWithoutATableUseAllPairs(testCase)
            [blocks, halfFraction] = patworks.doe.internal.boxBehnkenBlocks(8);
            testCase.verifyEqual(blocks, nchoosek(1:8, 2));
            testCase.verifyFalse(halfFraction);
            values = patworks.doe.internal.boxBehnken(8);
            pairs = nchoosek(1:8, 2);
            expected = zeros(4*size(pairs, 1), 8);
            for b = 1:size(pairs, 1)
                expected(4*b - 3:4*b, pairs(b, :)) = [-1 -1; -1 1; 1 -1; 1 1];
            end
            testCase.verifyEqual(values, expected);
        end
        function constructionNamesThePublishedDesign(testCase)
            [~, ~, tabulated] = patworks.doe.internal.boxBehnkenBlocks(6);
            [~, ~, half] = patworks.doe.internal.boxBehnkenBlocks(11);
            [~, ~, pairs] = patworks.doe.internal.boxBehnkenBlocks(8);
            testCase.verifyEqual(tabulated, ...
                "Box and Behnken (1960), Table 4, design 4: 6 blocks of 3 factors");
            testCase.verifyEqual(half, "Box and Behnken (1960), Table 4, design 8: " + ...
                "11 blocks of 5 factors, half fraction in each block");
            testCase.verifyEqual(pairs, ...
                "All 28 factor pairs (no tabulated Box-Behnken design for 8 factors)");
        end
    end
end

function entry = entryFor(list, numFactors)
    %entryFor - Reference entry of one design size
    entry = list([list.NumFactors] == numFactors);
end

function [schema, runs] = codedRuns(values)
    %codedRuns - Schema with bounds -1 and +1, and the runs as its table
    k = size(values, 2);
    schema = patworks.doe.FactorSchema("X" + (1:k), Bounds=repmat([-1 1], k, 1));
    runs = array2table(values, VariableNames=cellstr(schema.Names));
end

function M = quadraticMatrix(values)
    %quadraticMatrix - Constant, linear, interaction (i < j) and square columns
    [schema, runs] = codedRuns(values);
    M = patworks.doe.modelMatrix(schema, runs, Model="quadratic");
end

function verifyUncorrelated(testCase, M, k)
    %verifyUncorrelated - Linear and interaction columns are orthogonal to all others
    gram = M.'*M;
    offDiagonal = gram - diag(diag(gram));
    rows = 2:size(M, 2) - k;
    testCase.verifyEqual(offDiagonal(rows, :), zeros(numel(rows), size(M, 2)));
end

function spread = varianceSpread(k, numCenter)
    %varianceSpread - Relative range of the prediction variance at radius 0.9
    M = quadraticMatrix([patworks.doe.internal.boxBehnken(k); zeros(numCenter, k)]);
    stream = RandStream('mt19937ar', 'Seed', 7);
    points = randn(stream, 50, k);
    points = 0.9*points./sqrt(sum(points.^2, 2));
    F = quadraticMatrix(points);
    variance = sum((F/(M.'*M)).*F, 2);
    spread = (max(variance) - min(variance))/mean(variance);
end
