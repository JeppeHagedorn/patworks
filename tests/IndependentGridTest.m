classdef IndependentGridTest < matlab.unittest.TestCase
    %IndependentGridTest - Compare PATworks with independent Python references
    %   tests/fixtures/independent_grid.json holds synthetic, seeded data in
    %   six regimes (ordinary, nearly collinear, wide, weighted metrics, 1e-9
    %   and 1e9 scale) and references computed from first principles by
    %   tests/fixtures/make_independent_grid_fixture.py (Python standard
    %   library only; no Python is needed to run this test).
    %
    %   Inputs span 18 orders of magnitude, so each output is compared
    %   relative to the infinity norm of its reference array; zero
    %   references and integer supports must match exactly. Short direct
    %   calculations (filters, scatter corrections, scaling, metrics) allow
    %   1e-12; latent models, iterative directions, solves and quantiles
    %   allow 1e-10. A failing row names its scenario, check and error.
    %
    %   See also testSupport.comparisonGrid

    methods (Test)
        function directAndLatentComparisons(testCase)
            r = testSupport.comparisonGrid();
            testCase.assertEqual(height(r), 6*51 + 2);
            testCase.verifyEqual(numel(unique(r.Scenario + "." + r.Check)), height(r));
            testCase.verifyEmpty(r(~r.Passed, :));
            % The committed grid has no third-party witness rows.
            testCase.verifyFalse(any(r.Witness));
            testCase.verifyEqual(r.Agrees, r.Passed);
            % Recorded for the CI log: the worst relative discrepancy.
            [worst, at] = max(r.Relative);
            testCase.log(matlab.unittest.Verbosity.Terse, sprintf( ...
                'IndependentGridTest: %d checks, worst relative %.3g (%s %s).', ...
                height(r), worst, r.Scenario(at), r.Check(at)));
        end
    end
end
