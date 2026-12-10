classdef ScoreEllipseTest < matlab.unittest.TestCase
    %ScoreEllipseTest - The score ellipse is the Hotelling T² limit of the plotted components
    %   Closed forms for uncorrelated scores, the same numbers as
    %   patworks.plot.scores reports, the points outside, one component and
    %   the errors.

    methods (TestClassSetup)
        function addPaths(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function limitAndRadiiFollowTheirClosedForm(testCase)
            scores = [-2 0; -1 1; 0 -1; 1 1; 2 -1; 0 0];
            e = patworks.outliers.scoreEllipse(scores);
            n = 6;
            limit = 2 * (n^2 - 1) / (n * (n - 2)) * ...
                patworks.outliers.internal.fQuantile(0.95, 2, n - 2);
            testCase.verifyEqual(e.Limit, limit, RelTol=1e-14);
            testCase.verifyEqual(e.Center, mean(scores, 1));
            testCase.verifyEqual(e.Covariance, cov(scores));
            testCase.verifyEqual(e.Radii, sqrt(limit * var(scores)), RelTol=1e-14);
            testCase.verifySize(e.Curve, [241 2]);
            % Every point of the curve lies on the limit.
            centred = e.Curve - e.Center;
            testCase.verifyEqual(sum((centred / e.Covariance) .* centred, 2), ...
                repmat(limit, 241, 1), RelTol=1e-10);
            testCase.verifyEmpty(e.Outside);
            testCase.verifyEqual(e.Components, [1 2]);
            testCase.verifyEqual(e.Confidence, 0.95);
        end

        function matchesTheScoresPlot(testCase)
            d = patworks.datasets.load("beer");
            cal = d.role("calibration");
            model = fit(patworks.decomposition.PCA(NumComponents=3), cal);
            h = patworks.plot.scores(model, d, Components=[1 3], Visible="off");
            testCase.addTeardown(@() delete(h.Figure));
            scores = transform(model, d);
            e = patworks.outliers.scoreEllipse(model.XScores, Components=[1 3], Points=scores);
            testCase.verifyEqual(e.Limit, h.Info.T2Limit);
            testCase.verifyEqual(e.Radii, h.Info.EllipseRadii);
            testCase.verifyEqual(e.Center, h.Info.EllipseCenter);
            testCase.verifyEqual(e.Covariance, h.Info.Covariance);
            testCase.verifyEqual(e.Outside, h.Data.OutsideLimit);
            testCase.verifyEqual(e.Curve(:, 1).', h.Graphics.Ellipse.XData);
        end

        function flagsPointsOutsideAndTakesOneComponent(testCase)
            scores = [-2 0; -1 1; 0 -1; 1 1; 2 -1; 0 0];
            points = [0 0; 50 0; 0 50];
            e = patworks.outliers.scoreEllipse(scores, Points=points, Confidence=0.99, NumVertices=13);
            testCase.verifyEqual(e.Outside, [false; true; true]);
            testCase.verifySize(e.Curve, [13 2]);
            one = patworks.outliers.scoreEllipse(scores, Components=2, Points=points);
            half = sqrt(one.Limit * var(scores(:, 2)));
            testCase.verifyEqual(one.Curve, mean(scores(:, 2)) + [-half; half], RelTol=1e-14);
            testCase.verifyEqual(one.Outside, [false; false; true]);
            testCase.verifyEqual(one.Radii, half, RelTol=1e-14);
        end

        function rejectsWhatItCannotDraw(testCase)
            scores = [-2 0; -1 1; 0 -1; 1 1];
            testCase.verifyError(@() patworks.outliers.scoreEllipse(scores, Components=[1 2 2]), ...
                'patworks:outliers:EllipseComponents');
            testCase.verifyError(@() patworks.outliers.scoreEllipse(scores, Components=[1 3]), ...
                'patworks:outliers:Components');
            testCase.verifyError(@() patworks.outliers.scoreEllipse(scores(1:2, :)), ...
                'patworks:outliers:TooFewSamples');
            testCase.verifyError(@() patworks.outliers.scoreEllipse(scores, Points=[1 2 3]'), ...
                'patworks:outliers:PointsSize');
            testCase.verifyError(@() patworks.outliers.scoreEllipse(ones(2, 2, 2)), ...
                'patworks:outliers:ScoresSize');
        end
    end
end
