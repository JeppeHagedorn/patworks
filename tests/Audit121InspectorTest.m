classdef Audit121InspectorTest < matlab.unittest.TestCase
    %Audit121InspectorTest - Inspector fixes after version 1.2.0
    %   ScreeningInspector refits with the axis of the screen, PLSInspector
    %   describes a PLS that stopped early by its stable components,
    %   PreprocessingInspector takes text labels as Axis, and limit lines
    %   beyond the samples stay in view. Expected values are the axis itself
    %   and closed forms on the design [1 T] of the stable scores.

    methods (TestClassSetup)
        function addRepository(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end

    methods (TestMethodSetup)
        function closeFigures(testCase)
            before = findall(groot, 'Type', 'figure');
            testCase.addTeardown(@() delete(setdiff(findall(groot, 'Type', 'figure'), before)));
        end
    end

    methods
        function verifyLinesInView(testCase, fig, tag)
            % Every limit line with this tag lies inside its axes.
            lines = findall(fig, 'Tag', tag);
            testCase.assertNotEmpty(lines, tag);
            for k = 1:numel(lines)
                ax = lines(k).Parent;
                if string(lines(k).InterceptAxis) == "x"
                    limits = ax.XLim;
                else
                    limits = ax.YLim;
                end
                testCase.verifyGreaterThan(lines(k).Value, limits(1), tag);
                testCase.verifyLessThan(lines(k).Value, limits(2), tag);
            end
        end
    end

    methods (Test, TestTags = {'Graphics','Inspectors'})
        function screenAxisIsUsedForTheRefit(testCase)
            % The inspector gets no Axis=: positions in axis units keep the
            % columns the screen kept. The second axis has values that are
            % also valid column numbers (5 to 15 would be columns 5 to 14).
            [X, y] = threeBands();
            splits = patworks.modelSelection.makeSplits(size(X, 1), Method="venetian", NumFolds=4);
            coordinates = {linspace(1100, 2500, 100), linspace(1, 20, 100)};
            steps = {patworks.preprocessing.RangeSelector(Ranges=[1500 1800]), ...
                patworks.preprocessing.RangeSelector(Start=5, End=15)};
            kept = {coordinates{1} >= 1500 & coordinates{1} <= 1800, ...
                coordinates{2} >= 5 & coordinates{2} <= 15};
            testCase.assertEqual(nnz(kept{2}), 52);
            for k = 1:2
                result = patworks.modelSelection.screenPLS({steps(k)}, 1:3, X, y, ...
                    Splits=splits, Metadata=struct('XAxis', coordinates{k}), NJobs=1);
                inspector = patworks.inspector.ScreeningInspector(result, X, y);
                testCase.verifyEqual(inspector.Metadata.XAxis, coordinates{k});

                fitted = inspector.fitModel();
                support = getSupport(fitted.Steps{1});
                testCase.verifyEqual(reshape(logical(support), 1, []), kept{k});
                testCase.verifyEqual(predict(fitted, X), predict(result.BestEstimator, X), RelTol=1e-10);

                detail = inspector.createPLSInspector();
                testCase.verifyEqual(detail.getPreprocessedXAxis(), coordinates{k}(kept{k}), RelTol=1e-12);
                fig = inspector.inspect(Visible="off");
                testCase.verifyTrue(isgraphics(fig, 'figure'));
            end

            % An axis in the caller's own metadata is kept.
            own = patworks.inspector.ScreeningInspector(result, X, y, ...
                Metadata=struct('XAxis', coordinates{1}));
            testCase.verifyEqual(own.Metadata.XAxis, coordinates{1});
            testCase.verifyEqual(own.Axis, coordinates{2});
        end

        function rankDeficientPLSUsesItsStableComponents(testCase)
            % SNV on three variables leaves rank 2: a PLS asked for 3
            % components keeps 2, and the diagnostics are those of the
            % least-squares fit on [1 T(:,1:2)] (studentized residual: Cook &
            % Weisberg 1982; Cook's distance: Cook 1977).
            testCase.applyFixture(matlab.unittest.fixtures.SuppressedWarningsFixture( ...
                'patworks:regression:UnstableComponents'));
            [X, y] = threeVariables();
            n = size(X, 1);
            fitted = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.regression.PLS(NumComponents=3)}), X, y);
            pls = fitted.Steps{end};
            testCase.assertEqual(double(pls.MaxStableComponents), 2);
            XNew = X(1:5, :) .* [1.02 0.97 1.05];
            yNew = y(1:5) + 0.1*std(y);
            inspector = patworks.inspector.PLSInspector(fitted, X, y, XTest=XNew, YTest=yNew);

            Z = [ones(n, 1), pls.XScores(:, 1:2)];
            b = Z \ y;
            e = y - Z*b;
            h = sum((Z / (Z.'*Z)) .* Z, 2);
            s2 = sum(e.^2) / (n - 3);
            studentized = e ./ sqrt(s2*(1 - h));
            cook = e.^2 / (3*s2) .* h ./ (1 - h).^2;

            T = diagnostics(inspector);
            train = T.Cohort == "train";
            testCase.verifyEqual(T.StudentizedResidual(train), studentized, RelTol=1e-8, AbsTol=1e-10);
            testCase.verifyEqual(T.Leverage(train), h - 1/n, RelTol=1e-8, AbsTol=1e-10);
            testCase.verifyEqual(T.CooksDistance(train), cook, RelTol=1e-8, AbsTol=1e-10);
            testCase.verifyTrue(all(isnan(T.CooksDistance(~train))));

            % New rows: h of the calibration design, e/(s*sqrt(1+h)); the
            % leverage is that of the batch's own scores, without 1/n.
            scores = transform(pls, transform(fitted.Steps{1}, XNew));
            scores = scores(:, 1:2);
            ZNew = [ones(5, 1), scores];
            hNew = sum((ZNew / (Z.'*Z)) .* ZNew, 2);
            statistics = inspector.getRegressionStats("test");
            testCase.verifyEqual(statistics.Studentized, ...
                (yNew - ZNew*b) ./ sqrt(s2*(1 + hNew)), RelTol=1e-8, AbsTol=1e-10);
            testCase.verifyEqual(statistics.Leverages, ...
                diag(scores * ((scores.'*scores) \ scores.')), RelTol=1e-8, AbsTol=1e-10);

            figures = inspector.inspect(Visible="off");
            limit = findall(figures.distances_leverage_studentized, 'Tag', 'PATworksDistanceXLimit');
            testCase.assertNumElements(limit, 1);
            ordered = sort(h - 1/n);
            position = 1 + 0.95*(n - 1);
            low = floor(position);
            expected = ordered(low) + (position - low)*(ordered(low + 1) - ordered(low));
            testCase.verifyEqual(limit.Value, expected, RelTol=1e-8);
            testCase.assertTrue(isfield(figures, 'distances_cooks'));
            points = findobj(figures.distances_cooks, 'Type', 'scatter');
            testCase.verifyEqual(points.YData(:), cook, RelTol=1e-8, AbsTol=1e-10);

            % One page per count: page 3 has no Cook's distance, so the
            % interactive view opens on the stable count.
            influence = inspector.getRegressionInfluence();
            testCase.verifyEqual(influence.CooksDistance(:, 1, 2), cook, RelTol=1e-8, AbsTol=1e-10);
            testCase.verifyTrue(all(isnan(influence.CooksDistance(:, 1, 3))));
            [~, ~, view] = inspector.createCooksDistancePlot(Visible="off");
            testCase.verifyEqual(view.Component, 2);

            % A detector on all three components does not exist.
            testCase.verifyError(@() inspector.LeverageDetector, 'patworks:outliers:SingularScores');
            testCase.verifyError(@() inspector.StudentizedDetector, 'patworks:outliers:SingularScores');
        end

        function singularBatchKeepsTheDetectorIdentifier(testCase)
            % Two rows at the calibration mean have zero scores. The model
            % that stopped early raises what a full-rank model raises.
            testCase.applyFixture(matlab.unittest.fixtures.SuppressedWarningsFixture( ...
                'patworks:regression:UnstableComponents'));
            [X, y] = threeVariables();
            scaled = transform(fit(patworks.preprocessing.SNV(), X), X);
            for count = [3 2]
                model = fit(patworks.regression.PLS(NumComponents=count), scaled, y);
                testCase.assertEqual(double(model.MaxStableComponents), 2);
                inspector = patworks.inspector.PLSInspector(model, scaled, y, ...
                    XTest=repmat(double(model.XMean), 2, 1), YTest=y(1:2));
                testCase.verifyError(@() inspector.getRegressionStats("test"), ...
                    'patworks:outliers:SingularScores');
            end
        end

        function cellstrAxisIsOneState(testCase)
            X = [1 3 5 2; 2 2 3 5; 3 8 4 1; 4 5 1 3; 5 2 7 6; 6 7 2 4];
            pipeline = fit(patworks.Pipeline({patworks.preprocessing.StandardScaler(), ...
                patworks.preprocessing.IndexSelector(Features=[1 3]), ...
                patworks.decomposition.PCA(NumComponents=1)}), X);
            names = ["a" "b" "c" "d"];
            reference = patworks.inspector.PreprocessingInspector(pipeline, X, Axis=names);
            expected = reference.getStepData();

            for labels = {{'a', 'b', 'c', 'd'}, {'a'; 'b'; 'c'; 'd'}, categorical(names)}
                inspector = patworks.inspector.PreprocessingInspector(pipeline, X, Axis=labels{1});
                testCase.verifyEqual(inspector.Axis, names);
                states = inspector.getStepData();
                testCase.verifySize(states, [1 3]);
                testCase.verifyEqual(states, expected);
                testCase.verifyEqual(states(3).XAxis, ["a" "c"]);
                testCase.verifyEqual(inspector.getPreprocessedXAxis(), ["a" "c"]);
            end

            for wrong = {'abcd', struct('Name', {1, 2, 3, 4}), {1, 2, 3, 4}}
                testCase.verifyError(@() patworks.inspector.PreprocessingInspector( ...
                    pipeline, X, Axis=wrong{1}), 'patworks:inspector:AxisType');
            end
            testCase.verifyError(@() patworks.inspector.PreprocessingInspector( ...
                pipeline, X, Axis={'a', 'b'}), 'patworks:inspector:AxisSize');
        end

        function inspectorLimitLinesAreInView(testCase)
            % At 99.9 % confidence the T² and Q limits lie beyond every
            % sample, and so does the upper studentized limit.
            t = (1:24).';
            probe = (2.5:2:20.5).';
            X = sinusoids(t);
            y = responses(X, t);
            XTest = sinusoids(probe);
            model = fit(patworks.regression.PLS(NumComponents=3), X, y);
            inspector = patworks.inspector.PLSInspector(model, X, y, ...
                XTest=XTest, YTest=responses(XTest, probe), Confidence=0.999);
            T = diagnostics(inspector);
            testCase.assertLessThan(max(T.T2), inspector.HotellingT2CalibrationLimit);
            testCase.assertLessThan(max(T.Q), inspector.QResidualsLimit);
            limit = max(abs(T.StudentizedResidual));
            testCase.assertLessThan(max(T.StudentizedResidual), 0.6*limit);

            figures = inspector.inspect(["train" "test"], Visible="off");
            testCase.verifyLinesInView(figures.distances_hotelling_q, 'PATworksDistanceXLimit');
            testCase.verifyLinesInView(figures.distances_hotelling_q, 'PATworksDistanceYLimit');
            testCase.verifyLinesInView(figures.distances_q_y_residuals, 'PATworksDistanceYLimit');
            testCase.verifyLinesInView(figures.distances_leverage_studentized, 'PATworksDistanceXLimit');
            testCase.verifyLinesInView(figures.distances_leverage_studentized, 'PATworksDistanceYLimit');

            view = inspector.showDiagnostic(X="T2", Y="Q", Visible="off");
            testCase.verifyNumElements(findall(view, 'Tag', 'PATworksDiagnosticLimit'), 3);
            testCase.verifyLinesInView(view, 'PATworksDiagnosticLimit');
            % Other columns are drawn on fresh axes.
            inspector.setDiagnosticAxes(view, X="Leverage", Y="StudentizedResidual");
            testCase.verifyNumElements(findall(view, 'Tag', 'PATworksDiagnosticLimit'), 3);
            testCase.verifyLinesInView(view, 'PATworksDiagnosticLimit');
        end
    end
end

function [X, y] = threeBands()
    % 40 spectra of three overlapping bands on 100 channels.
    stream = RandStream('mt19937ar', 'Seed', 121);
    channel = 1:100;
    amounts = rand(stream, 40, 3);
    bands = [exp(-((channel - 32)/8).^2); exp(-((channel - 45)/6).^2); exp(-((channel - 60)/10).^2)];
    X = amounts*bands + 0.01*randn(stream, 40, 100);
    y = 2*amounts(:, 1) - amounts(:, 2) + 0.01*randn(stream, 40, 1);
end

function [X, y] = threeVariables()
    % Three channels of the 14 calibration rows of the diagnostics fixture.
    root = fileparts(mfilename('fullpath'));
    reference = jsondecode(fileread(fullfile(root, 'fixtures', 'sample_diagnostics_reference.json')));
    rows = 1:reference.NumCalibration;
    X = reference.X(rows, [1 5 10]);
    y = reshape(reference.y(rows), [], 1);
end

function X = sinusoids(t)
    X = [sin(t/3), cos(t/5), t/24, sin(t/7), cos(t/2), sin(t/11).^2];
end

function y = responses(X, t)
    y = 2*X(:, 1) - X(:, 2) + 0.5*X(:, 5) + 0.04*cos(3*t);
end
