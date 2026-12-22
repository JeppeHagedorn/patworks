classdef RemainingBaselineTest < matlab.unittest.TestCase
    %RemainingBaselineTest - Verify remaining baseline methods and intervals

    properties (TestParameter)
        iterativeCase = struct( ...
            'arplsBanded', struct('kind', "arpls", 'solver', "banded"), ...
            'arplsSparse', struct('kind', "arpls", 'solver', "sparse"), ...
            'aslsBanded', struct('kind', "asls", 'solver', "banded"), ...
            'aslsSparse', struct('kind', "asls", 'solver', "sparse"));
    end

    methods (Test)
        function iterativeResultDoesNotDependOnTheFittedSpectra(testCase, iterativeCase)
            % Since 1.0 every spectrum starts from unit weights. Up to 0.20
            % transform warm-started from the first fitted spectrum, so the
            % same spectrum was corrected differently after another fit.
            X = positiveSpectra();
            template = makeIterative(iterativeCase);

            fromFirst = transform(template.fit(X(1, :)), X(2, :));
            fromLast = transform(template.fit(X([3 1], :)), X(2, :));
            alone = fitTransform(template, X(2, :));

            testCase.verifyEqual(fromLast, fromFirst, AbsTol=1e-12);
            testCase.verifyEqual(alone, fromFirst, AbsTol=1e-12);
        end

        function aslsMatchesThePublishedIteration(testCase)
            % Eilers and Boelens (2005): z = (W + lambda*D'*D) \ (W*y), weight
            % p above z and 1 - p below, from unit weights until the
            % weights repeat. Dense reference, independent of the solver.
            X = positiveSpectra();
            lambda = 9;
            p = 0.05;
            P = size(X, 2);
            D = diff(eye(P), 2);
            expected = zeros(size(X));
            for row = 1:size(X, 1)
                y = X(row, :).';
                w = ones(P, 1);
                for iteration = 1:50
                    z = (diag(w) + lambda*(D.'*D)) \ (w .* y);
                    next = p*ones(P, 1);
                    next(y - z < 0) = 1 - p;
                    if isequal(next, w)
                        break
                    end
                    w = next;
                end
                expected(row, :) = (y - z).';
            end
            actual = fitTransform(patworks.preprocessing.AsLS(Lambda=lambda, ...
                Asymmetry=p, MaxIterations=50, NJobs=1), X);
            testCase.verifyEqual(actual, expected, AbsTol=1e-10);
        end

        function iterativePredictionIsRowIndependent(testCase, iterativeCase)
            X = positiveSpectra();
            template = makeIterative(iterativeCase);
            fitted = template.fit(X);

            batch = fitted.transform(X([3 1], :));
            separate = [fitted.transform(X(3, :)); fitted.transform(X(1, :))];

            testCase.verifyEqual(batch, separate, AbsTol=1e-10);
        end

        function iterativeZeroSpectraStayZero(testCase, iterativeCase)
            template = makeIterative(iterativeCase);

            Y = template.fitTransform(zeros(2, 9));

            testCase.verifyEqual(Y, zeros(2, 9), AbsTol=1e-12);
        end

        function aslsBandedMatchesSparseOnThreeVariables(testCase)
            % Both solvers use D'*D (Eilers 2003). Up to 0.20 the banded
            % one used 5 at its centre (an upstream special case) and
            % returned [-4 18 -4]/23.
            template = patworks.preprocessing.AsLS(Lambda=1, Asymmetry=0.5);

            Y = template.fitTransform([0 1 0]);

            testCase.verifyEqual(Y, [-4 8 -4]/13, AbsTol=1e-12);
        end

        function aslsSparsePreservesThreeVariableConvention(testCase)
            template = patworks.preprocessing.AsLS( ...
                Lambda=1, Asymmetry=0.5, Solver="sparse");

            Y = template.fitTransform([0 1 0]);

            testCase.verifyEqual(Y, [-4 8 -4]/13, AbsTol=1e-12);
        end

        function zeroSchedulingIsRejectedExplicitly(testCase)
            testCase.verifyError(@() patworks.preprocessing.ArPLS(NJobs=0), ...
                'patworks:parallel:InvalidNJobs');
            testCase.verifyError(@() patworks.preprocessing.AsLS(NJobs=0), ...
                'patworks:parallel:InvalidNJobs');
            testCase.verifyError(@() patworks.preprocessing.RubberbandBaseline(NJobs=0), ...
                'patworks:parallel:InvalidNJobs');
        end

        function defaultSplineMatchesEndpointLine(testCase)
            template = patworks.preprocessing.SplineBaseline();

            Y = template.fitTransform([1 4 3; 2 7 4]);

            testCase.verifyEqual(Y, [0 2 0; 0 4 0], AbsTol=1e-12);
        end

        function threeSplineAnchorsReproduceQuadraticAndExtrapolate(testCase)
            X = (0:6).^2;
            template = patworks.preprocessing.SplineBaseline(Indices=[2 4 6]);

            Y = template.fitTransform(X);

            testCase.verifyEqual(Y, zeros(1, 7), AbsTol=1e-11);
        end

        function fourSplineAnchorsReproduceCubic(testCase)
            grid = 0:8;
            X = grid.^3 + 0.5*grid.^2 + 2*grid + 3;
            template = patworks.preprocessing.SplineBaseline(Indices=[1 3 6 9]);

            Y = template.fitTransform(X);

            testCase.verifyEqual(Y, zeros(1, 9), AbsTol=1e-10);
        end

        function baselinesAreExactWhereTheyTouchTheSpectrum(testCase)
            % A line through both ends, a spline through its anchors and an
            % unclipped SNIP value leave zero there, not rounding noise that
            % autoscaling turns into a predictor.
            X = 1 + sin((1:20).' * (1:23) / 7) + (1:20).' / 9;
            Z = fitTransform(patworks.preprocessing.LinearBaseline(), X);
            testCase.verifyEqual(Z(:, [1 end]), zeros(20, 2));
            expected = X(:, 12) - (X(:, 1) + X(:, end)) / 2;
            testCase.verifyEqual(Z(:, 12), expected, AbsTol=1e-14);
            anchors = [1 8 15 23];
            Z = fitTransform(patworks.preprocessing.SplineBaseline(Indices=anchors), X);
            testCase.verifyEqual(Z(:, anchors), zeros(20, 4));
            Z = fitTransform(patworks.preprocessing.SNIPBaseline(Transform="lls"), X);
            testCase.verifyEqual(Z(:, [1 end]), zeros(20, 2));
        end

        function splineRejectsUnorderedAnchors(testCase)
            template = patworks.preprocessing.SplineBaseline(Indices=[3 2]);

            testCase.verifyError(@() template.fit([1 2 3]), ...
                'patworks:preprocessing:InvalidIndices');
        end

        function splineRejectsOneVariable(testCase)
            template = patworks.preprocessing.SplineBaseline();

            testCase.verifyError(@() template.fit(3), ...
                'patworks:preprocessing:InvalidIndices');
        end

        function rubberbandRemovesLowerHull(testCase)
            template = patworks.preprocessing.RubberbandBaseline();

            Y = template.fitTransform([1 6 2 9 3]);

            testCase.verifyEqual(Y, [0 4.5 0 6.5 0], AbsTol=1e-12);
        end

        function rubberbandTreatsRowsIndependently(testCase)
            template = patworks.preprocessing.RubberbandBaseline();

            Y = template.fitTransform([0 1 10 3 4; 1 2 3 4 5]);

            testCase.verifyEqual(Y, [0 0 8 0 0; zeros(1, 5)], AbsTol=1e-12);
        end

        function rubberbandHandlesOneVariable(testCase)
            template = patworks.preprocessing.RubberbandBaseline();

            Y = template.fitTransform([4; 7]);

            testCase.verifyEqual(Y, [0; 0], AbsTol=1e-12);
        end

        function rubberbandHandlesTwoVariables(testCase)
            template = patworks.preprocessing.RubberbandBaseline();

            Y = template.fitTransform([4 7; 2 3]);

            testCase.verifyEqual(Y, zeros(2, 2), AbsTol=1e-12);
        end

        function nonnegativeClipsNegativeValues(testCase)
            template = patworks.preprocessing.NonNegativeClip();

            Y = template.fitTransform([-2 0 3; 4 -5 -6]);

            testCase.verifyEqual(Y, [0 0 3; 4 0 0], AbsTol=1e-12);
        end

        function nonnegativeCanUseAbsoluteValues(testCase)
            template = patworks.preprocessing.NonNegativeClip(Mode="abs");

            Y = template.fitTransform([-2 0 3; 4 -5 -6]);

            testCase.verifyEqual(Y, [2 0 3; 4 5 6], AbsTol=1e-12);
        end

        function missingReferenceReturnsInput(testCase)
            X = [1 3 4; 2 7 9];
            template = patworks.preprocessing.ReferenceBaseline();

            Y = template.fitTransform(X);

            testCase.verifyEqual(Y, X, AbsTol=1e-12);
        end

        function plainSubtractionIgnoresScalingInterval(testCase)
            template = patworks.preprocessing.ReferenceBaseline( ...
                Reference=[1 2 3], Start=3, End=1, Axis=[100 200]);

            Y = template.fitTransform([3 5 7]);

            testCase.verifyEqual(Y, [2 3 4], AbsTol=1e-12);
        end

        function scalingIntervalHasExclusiveEnd(testCase)
            reference = [1 2 4 8];
            X = [3*reference + [5 0 0 7]; 2*reference + [3 0 0 11]];
            template = patworks.preprocessing.ReferenceBaseline( ...
                Reference=reference, ScaleReference=true, Start=2, End=4);

            [Y, fitted] = template.fitTransform(X);

            testCase.verifyEqual(fitted.ScalingIndices, [2 3]);
            testCase.verifyEqual(Y, [5 0 0 7; 3 0 0 11], AbsTol=1e-12);
        end

        function defaultScalingIncludesLastVariable(testCase)
            reference = [1 2 4 8];
            template = patworks.preprocessing.ReferenceBaseline( ...
                Reference=reference, ScaleReference=true);

            [Y, fitted] = template.fitTransform([2*reference; 3*reference]);

            testCase.verifyEqual(fitted.ScalingIndices, 1:4);
            testCase.verifyEqual(fitted.EndIndex, 5);
            testCase.verifyEqual(Y, zeros(2, 4), AbsTol=1e-12);
        end

        function scalingAxisIntervalKeepsValuesInside(testCase)
            % Axis values select every variable in [17, 32]: 20 and 30.
            template = patworks.preprocessing.ReferenceBaseline( ...
                Reference=ones(1, 4), ScaleReference=true, ...
                Start=17, End=32, Axis=[10 20 30 40]);

            [Y, fitted] = template.fitTransform([9 2 8 7]);

            testCase.verifyEqual(fitted.ScalingIndices, [2 3]);
            testCase.verifyEqual(fitted.ScalingAxis, [20 30]);
            testCase.verifyEqual(Y, [4 -3 3 2], AbsTol=1e-12);
        end

        function explicitZeroStartIsACoordinate(testCase)
            template = patworks.preprocessing.ReferenceBaseline( ...
                Reference=ones(1, 4), ScaleReference=true, Start=0, Axis=[-2 -1 0 1]);

            [Y, fitted] = template.fitTransform([9 9 2 2]);

            testCase.verifyEqual(fitted.Start, 0);
            testCase.verifyEqual(fitted.StartIndex, 3);
            testCase.verifyEqual(Y, [7 7 0 0], AbsTol=1e-12);
        end

        function defaultStartIsTheFirstVariableOnAnAxis(testCase)
            % An omitted Start is the first variable, never the axis value 0.
            template = patworks.preprocessing.ReferenceBaseline( ...
                Reference=ones(1, 4), ScaleReference=true, Axis=[-2 -1 0 1]);

            [Y, fitted] = template.fitTransform([9 9 2 2]);

            testCase.verifyEqual(fitted.StartIndex, 1);
            testCase.verifyEqual(fitted.ScalingIndices, 1:4);
            testCase.verifyEqual(Y, [3.5 3.5 -3.5 -3.5], AbsTol=1e-12);
        end

        function scalingSupportsDescendingAxis(testCase)
            template = patworks.preprocessing.ReferenceBaseline( ...
                Reference=ones(1, 4), ScaleReference=true, ...
                Start=30, End=20, Axis=[40 30 20 10]);

            [Y, fitted] = template.fitTransform([9 2 2 7]);

            testCase.verifyEqual(fitted.ScalingIndices, [2 3]);
            testCase.verifyEqual(Y, [7 0 0 5], AbsTol=1e-12);
        end

        function scalingRejectsZeroReferenceNormDuringPrediction(testCase)
            template = patworks.preprocessing.ReferenceBaseline( ...
                Reference=zeros(1, 3), ScaleReference=true);
            fitted = template.fit([1 2 3]);

            testCase.verifyError(@() fitted.transform([1 2 3]), ...
                'patworks:preprocessing:ZeroReferenceNorm');
        end

        function subtractionRejectsWrongReferenceWidth(testCase)
            template = patworks.preprocessing.ReferenceBaseline(Reference=[1 2]);

            testCase.verifyError(@() template.fit([1 2 3]), ...
                'patworks:preprocessing:ReferenceSize');
        end

        function scalingRejectsReversedInterval(testCase)
            template = patworks.preprocessing.ReferenceBaseline( ...
                Reference=ones(1, 3), ScaleReference=true, Start=3, End=2);

            testCase.verifyError(@() template.fit([1 2 3]), ...
                'patworks:preprocessing:InvalidInterval');
        end
    end
end

function transformer = makeIterative(iterativeCase)
    switch iterativeCase.kind
        case "arpls"
            transformer = patworks.preprocessing.ArPLS( ...
                Lambda=9, MaxIterations=4, MaxIterationsAfterWarmStart=2, ...
                Solver=iterativeCase.solver);
        case "asls"
            transformer = patworks.preprocessing.AsLS( ...
                Lambda=9, MaxIterations=4, MaxIterationsAfterWarmStart=2, ...
                Solver=iterativeCase.solver);
    end
end

function X = positiveSpectra()
    grid = linspace(-1, 1, 17);
    sampleIndices = (1:3).';
    X = 2 + 0.1*sampleIndices + ...
        (0.8 + 0.05*sampleIndices).*exp(-((grid + 0.2)/0.3).^2) + ...
        0.1*grid + 0.02*cos((5 + sampleIndices).*grid);
end
