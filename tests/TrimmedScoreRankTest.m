classdef TrimmedScoreRankTest < matlab.unittest.TestCase
    %TrimmedScoreRankTest - Minimum-norm TSR keeps every measurable direction
    %   In the deficient branch of patworks.internal.missingScores the
    %   minimum-norm solution used to come from pinv of the Gram matrix
    %   Z'Z (Z = F(O,:)'R*), which squares the condition number and drops
    %   directions whose singular-value ratio is below about sqrt(eps).
    %   Each case here lost a direction that way; the warning
    %   patworks:missing:IllConditioned is still raised.
    methods (TestClassSetup)
        function project(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function weakObservedBandStillDeterminesTheSecondContrast(testCase)
            % Orthogonal contrasts; column 4 is a 1e-4 copy of column 2.
            % Observing columns 1 and 4 fixes the first two contrasts to
            % +1; the unseen third has conditional mean 0, so the
            % conditional response is 1/4 + 2*1 - 0 = 2.25.
            h = hadamard(8);
            x = [3*h(:,2), 2*h(:,3), h(:,4), 2e-4*h(:,3)];
            y = h(:,2)/4 + 2*h(:,3) - h(:,4);
            pca = fit(patworks.decomposition.PCA(NumComponents=3, StoreCovariance=true), x);
            pls = fit(patworks.regression.PLS(NumComponents=3, StoreCovariance=true), x, y);
            query = [3 NaN NaN 2e-4];
            expected = [3 2 0 2e-4];
            id = 'patworks:missing:IllConditioned';
            t = testCase.verifyWarning(@() transform(pca, query, MissingX="tsr"), id);
            yhat = testCase.verifyWarning(@() predict(pls, query, MissingX="tsr"), id);
            % Before the fix: reconstruction [3 0 0 0] and prediction 0.25.
            testCase.verifyEqual(inverseTransform(pca, t), expected, AbsTol=1e-10);
            testCase.verifyEqual(yhat, 2.25, AbsTol=1e-10);
        end

        function dependentObservedRowsDoNotLoseAWeakDirection(testCase)
            % Three variables observed but only two independent: Z has
            % singular values 1, 1e-9 and 0. Squaring 1e-9 before the rank
            % decision also discarded the second direction.
            f = diag([1 1e-9 0 1]);
            rotations = [eye(2), zeros(2,1); zeros(1,3); 0 0 1];
            id = 'patworks:missing:IllConditioned';
            t = testCase.verifyWarning(@() patworks.internal.missingScores( ...
                [1 2 0 NaN], "tsr", rotations, rotations, f), id);
            testCase.verifyEqual(t, [1 2 0], AbsTol=1e-12);
        end

        function fewerObservedThanComponentsSolvesInObservedSpace(testCase)
            % Two observed variables, three components. R* and F(O,:) each
            % have condition 1e8 (rcond above 1e-12) but Z' = R*'F(O,:) has
            % singular values 1 and 1e-16, below pinv's tolerance even
            % without squaring. F(O,:)a = x* is solved by QR instead.
            % Complete-row scores are x*R, so t(2) = 1e-8*x(2) = 2e-8.
            rotations = diag([1 1e-8 1]);
            f = diag([1 1e-8 1]);
            id = 'patworks:missing:IllConditioned';
            t = testCase.verifyWarning(@() patworks.internal.missingScores( ...
                [1 2 NaN], "tsr", rotations, rotations, f), id);
            testCase.verifyEqual(t(2), 2e-8, RelTol=1e-12);
            testCase.verifyEqual(t([1 3]), [1 0], AbsTol=1e-14);
        end
    end
end
