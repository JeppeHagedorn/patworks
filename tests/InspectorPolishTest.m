classdef InspectorPolishTest < matlab.unittest.TestCase
    %InspectorPolishTest - Titles, labels, Cook's view and component stepping
    %   Covers the figures that PLSInspector.inspect and PCAInspector.inspect
    %   return: every axes has a title, weights, rotations and coefficients
    %   are not labelled "Loading", Cook's distance has its own figure with
    %   the 4/N line, the scores legend has one T² ellipse entry drawn as a
    %   line, the X-score versus Y-score view is drawn by InnerRelationsPlot,
    %   and setScoreComponents (and the controls that call it) redraw a
    %   scores figure for another component pair. Expected values come from
    %   the fitted model, closed forms and patworks.inspector.
    %   regressionInfluence, not from the inspector.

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

    methods (Test, TestTags = {'Graphics','Inspectors'})
        function everyPlsInspectFigureHasATitle(testCase)
            [model, X, y, Xtest, ytest] = plsFixture();
            inspector = patworks.inspector.PLSInspector(model, X, y, XTest=Xtest, YTest=ytest);

            figures = inspector.inspect(["train" "test"], Visible="off");

            testCase.verifyTitles(figures);
            expected = ["scores_1" "variance_x" "variance_y" "loadings_x" ...
                "loadings_weights" "loadings_rotations" "regression_coefficients" ...
                "x_vs_y_scores" "distances_hotelling_q" ...
                "distances_q_y_residuals" "distances_leverage_studentized" ...
                "distances_cooks" "predicted_vs_actual" "residuals" "qq_plot" ...
                "residual_distribution" "raw_spectra" "diagnostics"];
            testCase.verifyEqual(sort(string(fieldnames(figures))).', sort(expected));
            testCase.verifyEqual(titleOf(figures.distances_leverage_studentized), ...
                "Studentized Residuals vs Leverage");
            testCase.verifyEqual(titleOf(figures.distances_q_y_residuals), ...
                "Q Residuals vs Y Residuals");
            testCase.verifyEqual(titleOf(figures.predicted_vs_actual), "Predicted vs Actual");
            testCase.verifyEqual(titleOf(figures.loadings_x), "X-Loadings");
            testCase.verifyEqual(titleOf(figures.variance_y), "Explained Y Variance by Component");
        end

        function everyPcaInspectFigureHasATitle(testCase)
            [~, X, ~, Xtest] = plsFixture();
            model = patworks.decomposition.PCA(NumComponents=3).fit(X);
            inspector = patworks.inspector.PCAInspector(model, X, XTest=Xtest);

            figures = inspector.inspect(["train" "test"], Visible="off");

            testCase.verifyTitles(figures);
            testCase.verifyEqual(sort(string(fieldnames(figures))).', ...
                sort(["scores_1" "loadings" "variance" "distances" "raw_spectra" "diagnostics"]));
            testCase.verifyEqual(titleOf(figures.loadings), "Loadings");
            testCase.verifyEqual(yLabelOf(figures.loadings), "Loading");
        end

        function limitLinesStayOutOfTheLegends(testCase)
            [model, X, y, Xtest, ytest] = plsFixture();
            inspector = patworks.inspector.PLSInspector(model, X, y, XTest=Xtest, YTest=ytest);

            figures = inspector.inspect(["train" "test"], Visible="off");

            % An unnamed limit line used to appear as "data1".
            views = ["distances_q_y_residuals" "distances_leverage_studentized" "distances_cooks"];
            for view = views
                shown = findall(figures.(view), 'Type', 'legend');
                testCase.assertNumElements(shown, 1, view);
                testCase.verifyTrue(all(ismember(string(shown.String), ["Train" "Test"])), view);
            end
        end

        function weightsRotationsAndCoefficientsAreNotLabelledLoading(testCase)
            [model, X, y] = plsFixture();
            inspector = patworks.inspector.PLSInspector(model, X, y);

            figures = inspector.inspect(Visible="off");

            testCase.verifyEqual(yLabelOf(figures.regression_coefficients), "Regression coefficient");
            testCase.verifyEqual(yLabelOf(figures.loadings_rotations), "X rotation");
            testCase.verifyEqual(yLabelOf(figures.loadings_weights), "X weight");
            testCase.verifyEqual(yLabelOf(figures.loadings_x), "Loading");
            drawn = findobj(figures.loadings_weights, '-property', 'DisplayName');
            testCase.verifyTrue(all(ismember(["LV1" "LV2" "LV3"], string({drawn.DisplayName}))));
        end

        function coefficientLegendNamesResponses(testCase)
            [model, X, Y] = twoResponseFixture();
            inspector = patworks.inspector.PLSInspector(model, X, Y);

            figures = inspector.inspect(Response=2, Visible="off");

            drawn = findobj(figures.regression_coefficients, '-property', 'DisplayName');
            names = string({drawn.DisplayName});
            testCase.verifyTrue(all(ismember(["Response 1" "Response 2"], names)));
            testCase.verifyFalse(any(startsWith(names, "LV")));
        end

        function loadingsPlotTakesAValueLabel(testCase)
            P = [1 2; 3 4; 5 6];

            weights = patworks.plotting.LoadingsPlot(P, Components=1:2, ValueLabel="X weight");
            coefficient = patworks.plotting.LoadingsPlot(P, ComponentLabel="LV", ...
                ValueLabel="Regression coefficient");
            loading = patworks.plotting.LoadingsPlot(P, ValueLabel='');
            [~, ax] = weights.show(Visible="off");
            [~, single] = coefficient.show(Visible="off");
            [~, standard] = loading.show(Visible="off");

            testCase.verifyEqual(string(ax.YLabel.String), "X weight");
            testCase.verifyEqual(string(ax.Title.String), "X weight: PC1, PC2");
            testCase.verifyEqual(string(single.YLabel.String), "Regression coefficient");
            testCase.verifyEqual(string(single.Title.String), "Regression coefficient: LV1");
            testCase.verifyEqual(string(standard.YLabel.String), "Loading");
            testCase.verifyEqual(string(standard.Title.String), "PC1 Loadings");
        end

        function cooksDistanceFigureMatchesTheClosedForm(testCase)
            [model, X, y] = plsFixture();
            inspector = patworks.inspector.PLSInspector(model, X, y);

            figures = inspector.inspect(Visible="off");

            testCase.assertTrue(isfield(figures, 'distances_cooks'));
            points = findobj(figures.distances_cooks, 'Type', 'scatter');
            testCase.assertNumElements(points, 1);
            % Classical Cook's distance of the least-squares fit of y on the
            % scores with an intercept (Cook 1977).
            n = size(X, 1);
            design = [ones(n, 1), model.transform(X)];
            leverage = sum((design / (design.' * design)) .* design, 2);
            residual = y - model.predict(X);
            p = size(design, 2);
            expected = residual.^2 ./ (p * sum(residual.^2) / (n - p)) .* leverage ./ (1 - leverage).^2;
            testCase.verifyEqual(points.XData(:), (1:n).');
            testCase.verifyEqual(points.YData(:), expected, RelTol=1e-8, AbsTol=1e-12);
            reference = patworks.inspector.regressionInfluence(model, X, y);
            testCase.verifyEqual(points.YData(:), reference.CooksDistance(:, 1, end), AbsTol=1e-12);

            limitLine = findall(figures.distances_cooks, 'Tag', 'PATworksDistanceYLimit');
            testCase.assertNumElements(limitLine, 1);
            testCase.verifyEqual(limitLine.Value, 4/n, AbsTol=1e-15);
            testCase.verifyTrue(startsWith(string(limitLine.Label), "4/N"));
            shown = findobj(figures.distances_cooks, 'Type', 'axes');
            testCase.verifyEqual(string(shown.Title.String), "Cook's Distance");
            testCase.verifyEqual(string(shown.YLabel.String), "Cook's Distance");
            testCase.verifyGreaterThanOrEqual(shown.YLim(2), max([expected; 4/n]));
        end

        function cooksDistanceFigureFollowsTheResponse(testCase)
            [model, X, Y] = twoResponseFixture();
            inspector = patworks.inspector.PLSInspector(model, X, Y);

            figures = inspector.inspect(Response=2, Visible="off");

            reference = patworks.inspector.regressionInfluence(model, X, Y);
            points = findobj(figures.distances_cooks, 'Type', 'scatter');
            testCase.assertNumElements(points, 1);
            testCase.verifyEqual(points.YData(:), reference.CooksDistance(:, 2, end), AbsTol=1e-12);
            testCase.verifyEqual(titleOf(figures.distances_cooks), "Cook's Distance (Response 2)");
        end

        function cooksDistanceFigureIsLeftOutWhenUndefined(testCase)
            % regressionInfluence does not define Cook's distance for a
            % rotated predictor; the other figures are still created.
            [base, X, Y] = twoResponseFixture();
            R = [cos(0.6) -sin(0.6); sin(0.6) cos(0.6)];
            model = patworks.decomposition.RotatedPredictor(base, R);
            inspector = patworks.inspector.PLSInspector(model, X, Y);

            figures = inspector.inspect(Visible="off");

            testCase.verifyFalse(isfield(figures, 'distances_cooks'));
            testCase.verifyTrue(isgraphics(figures.distances_leverage_studentized, 'figure'));
            testCase.verifyTitles(figures);
        end

        function scoresLegendHasOneEllipseEntryDrawnAsALine(testCase)
            [model, X, y, Xtest, ytest] = plsFixture();
            inspector = patworks.inspector.PLSInspector(model, X, y, XTest=Xtest, YTest=ytest);

            figures = inspector.inspect(["train" "test"], Visible="off");

            shown = findobj(figures.scores_1, 'Type', 'axes');
            testCase.assertNumElements(shown, 1);
            entries = string(shown.Legend.String);
            expected = "95% Hotelling T" + char(178) + " ellipse";
            testCase.verifyEqual(nnz(contains(entries, "ellipse", IgnoreCase=true)), 1);
            testCase.verifyTrue(all(ismember(["Train" "Test" expected], entries)));
            curve = findall(shown, 'Tag', 'PATworksScoreEllipse');
            testCase.assertNumElements(curve, 1);
            % A line has a line as its legend icon; the patch had a box.
            testCase.verifyEqual(string(curve.Type), "line");
            testCase.verifyEqual(string(curve.LineStyle), "--");
            testCase.verifyEqual(curve.Color, [225 87 89]/255, AbsTol=1e-12);
            testCase.verifyEqual(string(curve.DisplayName), expected);
            testCase.verifyEmpty(findall(shown, 'Type', 'patch'));
            testCase.verifyEllipse(curve, model.transform(X), [1 2], 0.95);
        end

        function settingScoreComponentsRedrawsEveryCohortAndTheEllipse(testCase)
            [model, X, y, Xtest, ytest] = plsFixture();
            inspector = patworks.inspector.PLSInspector(model, X, y, XTest=Xtest, YTest=ytest, ...
                Confidence=0.9);
            figures = inspector.inspect(["train" "test"], Visible="off");
            shownFigure = figures.scores_1;
            before = findall(shownFigure, 'Tag', 'PATworksScoreEllipse');
            firstCurve = [before.XData(:) before.YData(:)];
            % Hidden figures made for export carry no controls.
            testCase.verifyEmpty(findall(shownFigure, 'Type', 'uicontrol'));

            shown = inspector.setScoreComponents(shownFigure, [3 1]);

            calibration = model.transform(X);
            external = model.transform(Xtest);
            testCase.verifyEqual(findobj(shownFigure, 'Type', 'axes'), shown);
            points = findobj(shown, 'Type', 'scatter', 'DisplayName', 'Train');
            testCase.assertNumElements(points, 1);
            testCase.verifyEqual(points.XData(:), calibration(:, 3), AbsTol=1e-12);
            testCase.verifyEqual(points.YData(:), calibration(:, 1), AbsTol=1e-12);
            testPoints = findobj(shown, 'Type', 'scatter', 'DisplayName', 'Test');
            testCase.assertNumElements(testPoints, 1);
            testCase.verifyEqual(testPoints.XData(:), external(:, 3), AbsTol=1e-12);
            testCase.verifyEqual(testPoints.YData(:), external(:, 1), AbsTol=1e-12);
            % Cohort colours are kept.
            testCase.verifyEqual(points.CData, [78 121 167]/255, AbsTol=1e-12);
            testCase.verifyEqual(testPoints.CData, [242 142 43]/255, AbsTol=1e-12);
            testCase.verifyEqual(string(shown.XLabel.String), sprintf("LV3 (%.1f%% X, %.1f%% Y)", ...
                100*model.ExplainedXVarianceRatio(3), 100*model.ExplainedYVarianceRatio(3)));
            testCase.verifyEqual(string(shown.YLabel.String), sprintf("LV1 (%.1f%% X, %.1f%% Y)", ...
                100*model.ExplainedXVarianceRatio(1), 100*model.ExplainedYVarianceRatio(1)));
            testCase.verifyEqual(string(shown.Title.String), "Scores");
            testCase.verifyEqual(string(shown.XLimMode), "auto");
            testCase.verifyLessThanOrEqual(shown.XLim(1), min([calibration(:, 3); external(:, 3)]));
            testCase.verifyGreaterThanOrEqual(shown.XLim(2), max([calibration(:, 3); external(:, 3)]));
            entries = string(shown.Legend.String);
            expected = "90% Hotelling T" + char(178) + " ellipse";
            testCase.verifyTrue(all(ismember(["Train" "Test" expected], entries)));
            testCase.verifyEqual(nnz(contains(entries, "ellipse")), 1);

            curve = findall(shown, 'Tag', 'PATworksScoreEllipse');
            testCase.assertNumElements(curve, 1);
            testCase.verifyEllipse(curve, calibration, [3 1], 0.9);
            testCase.verifyNotEqual([curve.XData(:) curve.YData(:)], firstCurve);
        end

        function pcaScoresFigureStepsThroughComponents(testCase)
            [~, X, ~, Xtest] = plsFixture();
            model = patworks.decomposition.PCA(NumComponents=3).fit(X);
            inspector = patworks.inspector.PCAInspector(model, X, XTest=Xtest);
            figures = inspector.inspect(["train" "test"], Visible="off");

            shown = inspector.setScoreComponents(figures.scores_1, [2 3]);

            calibration = model.transformLatent(X);   % raw scores, as the inspector
            external = model.transformLatent(Xtest);
            points = findobj(shown, 'Type', 'scatter', 'DisplayName', 'Train');
            testPoints = findobj(shown, 'Type', 'scatter', 'DisplayName', 'Test');
            testCase.assertNumElements(points, 1);
            testCase.assertNumElements(testPoints, 1);
            testCase.verifyEqual([points.XData(:) points.YData(:)], calibration(:, [2 3]), AbsTol=1e-12);
            testCase.verifyEqual([testPoints.XData(:) testPoints.YData(:)], external(:, [2 3]), AbsTol=1e-12);
            testCase.verifyEqual(string(shown.XLabel.String), ...
                sprintf("PC2 (%.1f%%)", 100*model.ExplainedVarianceRatio(2)));
            testCase.verifyEqual(string(shown.YLabel.String), ...
                sprintf("PC3 (%.1f%%)", 100*model.ExplainedVarianceRatio(3)));
            curve = findall(shown, 'Tag', 'PATworksScoreEllipse');
            testCase.assertNumElements(curve, 1);
            testCase.verifyEllipse(curve, calibration, [2 3], 0.95);
        end

        function oneComponentViewTakesOneComponent(testCase)
            [model, X, y] = plsFixture();
            inspector = patworks.inspector.PLSInspector(model, X, y);
            testCase.addTeardown(@() inspector.closeFigures());
            figures = inspector.createLatentScoresFigures("train", 2, Visible="off", ShowControls=true);

            shown = inspector.setScoreComponents(figures.scores_1, 3);

            calibration = model.transform(X);
            points = findobj(shown, 'Type', 'scatter');
            testCase.assertNumElements(points, 1);
            testCase.verifyEqual(points.XData(:), (1:size(X, 1)).');
            testCase.verifyEqual(points.YData(:), calibration(:, 3), AbsTol=1e-12);
            testCase.verifyEqual(string(shown.YLabel.String), "LV3");
            % Controls belong to pair views.
            testCase.verifyEmpty(findall(figures.scores_1, 'Type', 'uicontrol'));
            testCase.verifyError(@() inspector.setScoreComponents(figures.scores_1, [1 2]), ...
                'patworks:inspector:InvalidComponent');
        end

        function controlsChooseAndStepComponents(testCase)
            [model, X, y, Xtest, ytest] = plsFixture();
            inspector = patworks.inspector.PLSInspector(model, X, y, XTest=Xtest, YTest=ytest);
            testCase.addTeardown(@() inspector.closeFigures());
            calibration = model.transform(X);

            figures = inspector.createLatentScoresFigures(["train" "test"], [1 2], ...
                Visible="off", ShowControls=true);

            shownFigure = figures.scores_1;
            xMenu = findall(shownFigure, 'Tag', 'PATworksScoreXComponent');
            yMenu = findall(shownFigure, 'Tag', 'PATworksScoreYComponent');
            testCase.assertNumElements(xMenu, 1);
            testCase.assertNumElements(yMenu, 1);
            testCase.verifyEqual(reshape(string(xMenu.String), 1, []), ["LV1" "LV2" "LV3"]);
            testCase.verifyEqual([xMenu.Value yMenu.Value], [1 2]);

            % The y menu chooses LV3.
            yMenu.Value = 3;
            choose = yMenu.Callback;
            choose(yMenu, []);
            testCase.verifyPair(shownFigure, calibration, [1 3]);

            % Choosing the component of the other axis swaps the axes.
            xMenu.Value = 3;
            choose = xMenu.Callback;
            choose(xMenu, []);
            testCase.verifyPair(shownFigure, calibration, [3 1]);
            testCase.verifyEqual([xMenu.Value yMenu.Value], [3 1]);

            inspector.setScoreComponents(shownFigure, [1 2]);
            testCase.verifyEqual([xMenu.Value yMenu.Value], [1 2]);
            nextButton = findall(shownFigure, 'Tag', 'PATworksScoreNext');
            previousButton = findall(shownFigure, 'Tag', 'PATworksScorePrevious');
            testCase.assertNumElements(nextButton, 1);
            testCase.assertNumElements(previousButton, 1);
            forward = nextButton.Callback;
            back = previousButton.Callback;
            forward(nextButton, []);
            testCase.verifyPair(shownFigure, calibration, [2 3]);
            testCase.verifyEqual([xMenu.Value yMenu.Value], [2 3]);
            forward(nextButton, []);   % no fourth component: nothing changes
            testCase.verifyPair(shownFigure, calibration, [2 3]);
            back(previousButton, []);
            testCase.verifyPair(shownFigure, calibration, [1 2]);
            back(previousButton, []);  % no component 0: nothing changes
            testCase.verifyPair(shownFigure, calibration, [1 2]);
            testCase.verifyEqual([xMenu.Value yMenu.Value], [1 2]);
        end

        function controlsCanBeTurnedOff(testCase)
            [model, X, y] = plsFixture();
            inspector = patworks.inspector.PLSInspector(model, X, y);
            testCase.addTeardown(@() inspector.closeFigures());

            hidden = inspector.createLatentScoresFigures("train", [1 2], Visible="off");
            without = inspector.createLatentScoresFigures("train", [1 2], Visible="off", ShowControls=false);

            testCase.verifyEmpty(findall(hidden.scores_1, 'Type', 'uicontrol'));
            testCase.verifyEmpty(findall(without.scores_1, 'Type', 'uicontrol'));

            % inspect closes the figures above and passes the option on.
            figures = inspector.inspect(Visible="off", ShowControls=true);

            testCase.verifyNumElements(findall(figures.scores_1, 'Style', 'popupmenu'), 2);
            testCase.verifyNumElements(findall(figures.scores_1, 'Style', 'pushbutton'), 2);
            testCase.verifyError(@() inspector.createLatentScoresFigures("train", [1 2], ...
                Visible="off", ShowControls="always"), 'patworks:inspector:InvalidShowControls');
            testCase.verifyError(@() inspector.inspect(Visible="off", ShowControls=2), ...
                'patworks:inspector:InvalidShowControls');
        end

        function invalidComponentsAndFiguresAreRejected(testCase)
            [model, X, y] = plsFixture();
            inspector = patworks.inspector.PLSInspector(model, X, y);
            other = patworks.inspector.PLSInspector(model, X, y);
            testCase.addTeardown(@() other.closeFigures());
            figures = inspector.inspect(Visible="off");
            shownFigure = figures.scores_1;
            calibration = model.transform(X);

            testCase.verifyError(@() inspector.setScoreComponents(shownFigure, [1 4]), ...
                'patworks:inspector:InvalidComponent');
            testCase.verifyError(@() inspector.setScoreComponents(shownFigure, [0 1]), ...
                'patworks:inspector:InvalidComponent');
            testCase.verifyError(@() inspector.setScoreComponents(shownFigure, [1.5 2]), ...
                'patworks:inspector:InvalidComponent');
            testCase.verifyError(@() inspector.setScoreComponents(shownFigure, [2 2]), ...
                'patworks:inspector:InvalidComponent');
            testCase.verifyError(@() inspector.setScoreComponents(shownFigure, [1 2 3]), ...
                'patworks:inspector:InvalidComponent');
            testCase.verifyError(@() inspector.setScoreComponents(shownFigure, 2), ...
                'patworks:inspector:InvalidComponent');
            testCase.verifyError(@() inspector.setScoreComponents(shownFigure, []), ...
                'patworks:inspector:InvalidComponent');
            testCase.verifyError(@() inspector.setScoreComponents(shownFigure, {[1 2]}), ...
                'patworks:inspector:InvalidComponent');
            testCase.verifyError(@() inspector.setScoreComponents(shownFigure, "LV1"), ...
                'patworks:inspector:InvalidComponent');
            % A rejected request leaves the view as it was.
            testCase.verifyPair(shownFigure, calibration, [1 2]);

            testCase.verifyError(@() inspector.setScoreComponents(figures.loadings_x, [1 2]), ...
                'patworks:inspector:InvalidScoresFigure');
            testCase.verifyError(@() inspector.setScoreComponents(42, [1 2]), ...
                'patworks:inspector:InvalidScoresFigure');
            foreign = other.createLatentScoresFigures("train", [1 2], Visible="off");
            testCase.verifyError(@() inspector.setScoreComponents(foreign.scores_1, [2 3]), ...
                'patworks:inspector:InvalidScoresFigure');
        end

        function xScoreVersusYScoreViewUsesTheInnerRelationDisplay(testCase)
            [model, X, y, Xtest, ytest] = plsFixture();
            inspector = patworks.inspector.PLSInspector(model, X, y, XTest=Xtest, YTest=ytest);

            figures = inspector.inspect(["train" "test"], Visible="off");

            shown = findobj(figures.x_vs_y_scores, 'Type', 'axes');
            testCase.assertNumElements(shown, 1);
            testCase.verifyEqual(string(shown.Title.String), "X Scores vs Y Scores");
            testCase.verifyEqual(string(shown.XLabel.String), ...
                sprintf("X-LV1 (%.1f%% X)", 100*model.ExplainedXVarianceRatio(1)));
            testCase.verifyEqual(string(shown.YLabel.String), ...
                sprintf("Y-LV1 (%.1f%% Y)", 100*model.ExplainedYVarianceRatio(1)));
            [xScores, yScores] = model.transform(X, y);
            [xExternal, yExternal] = model.transform(Xtest, ytest);
            points = findobj(shown, 'Tag', 'InnerRelationsCalibration');
            testPoints = findobj(shown, 'Tag', 'InnerRelationsTest');
            testCase.assertNumElements(points, 1);
            testCase.assertNumElements(testPoints, 1);
            testCase.verifyEqual(points.XData(:), xScores(:, 1), AbsTol=1e-12);
            testCase.verifyEqual(points.YData(:), yScores(:, 1), AbsTol=1e-12);
            testCase.verifyEqual(testPoints.XData(:), xExternal(:, 1), AbsTol=1e-12);
            testCase.verifyEqual(testPoints.YData(:), yExternal(:, 1), AbsTol=1e-12);
            testCase.verifyNumElements(findobj(shown, 'Tag', 'InnerRelationsCalibrationFit'), 1);
            card = findall(shown, 'Tag', 'InnerRelationsStatistics');
            testCase.assertNumElements(card, 1);
            testCase.verifyTrue(contains(strjoin(string(card.String), newline), "Train:"), ...
                'The card names the cohort as the legend does.');
            testCase.verifyTrue(all(ismember(["Train" "Test" "Train fit"], ...
                string(shown.Legend.String))));
            % One window; the component is stepped, not opened anew.
            testCase.verifyFalse(isfield(figures, 'x_vs_y_scores_2'));
            second = inspector.setXYScoresComponent(figures.x_vs_y_scores, 2);
            testCase.verifyEqual(findobj(figures.x_vs_y_scores, 'Type', 'axes'), second);
            testCase.verifyTrue(startsWith(string(second.XLabel.String), "X-LV2 ("));
            testCase.verifyTrue(startsWith(string(second.YLabel.String), "Y-LV2 ("));
            points = findobj(second, 'Tag', 'InnerRelationsCalibration');
            testCase.verifyEqual(points.XData(:), xScores(:, 2), AbsTol=1e-12);
            testCase.verifyEqual(points.YData(:), yScores(:, 2), AbsTol=1e-12);
            testCase.verifyError(@() inspector.setXYScoresComponent(figures.x_vs_y_scores, 9), ...
                'patworks:inspector:InvalidComponent');
            testCase.verifyError(@() inspector.setXYScoresComponent(figures.scores_1, 1), ...
                'patworks:inspector:InvalidScoresFigure');
        end

        function xScoreVersusYScoreViewDrawsTheValidationSet(testCase)
            [model, X, y, Xvalidation, yvalidation] = plsFixture();
            inspector = patworks.inspector.PLSInspector(model, X, y, ...
                XValidation=Xvalidation, YValidation=yvalidation);

            figures = inspector.inspect(["train" "val"], Visible="off");

            shown = findobj(figures.x_vs_y_scores, 'Type', 'axes');
            testCase.assertNumElements(shown, 1);
            [xScores, yScores] = model.transform(Xvalidation, yvalidation);
            points = findobj(shown, 'Tag', 'InnerRelationsValidation');
            testCase.assertNumElements(points, 1);
            testCase.verifyEqual(points.XData(:), xScores(:, 1), AbsTol=1e-12);
            testCase.verifyEqual(points.YData(:), yScores(:, 1), AbsTol=1e-12);
            testCase.verifyEmpty(findobj(shown, 'Tag', 'InnerRelationsTest'));
            % Cook's distance belongs to the calibration samples only.
            cooks = findobj(figures.distances_cooks, 'Type', 'scatter');
            testCase.assertNumElements(cooks, 1);
            testCase.verifyNumElements(cooks.XData, size(X, 1));
        end
    end

    methods (Access = private)
        function verifyTitles(testCase, figures)
            % Every axes of every returned figure has a non-empty title.
            names = fieldnames(figures);
            for k = 1:numel(names)
                testCase.verifyTrue(isgraphics(figures.(names{k}), 'figure'), names{k});
                shown = findobj(figures.(names{k}), 'Type', 'axes');
                testCase.verifyNotEmpty(shown, names{k});
                for a = 1:numel(shown)
                    caption = strjoin(reshape(string(shown(a).Title.String), 1, []), "");
                    testCase.verifyGreaterThan(strlength(strtrim(caption)), 0, ...
                        "No title in " + string(names{k}));
                end
            end
        end

        function verifyPair(testCase, shownFigure, calibration, pair)
            % The calibration points of the scores figure are the columns PAIR.
            shown = findobj(shownFigure, 'Type', 'axes');
            testCase.assertNumElements(shown, 1);
            points = findobj(shown, 'Type', 'scatter', 'DisplayName', 'Train');
            testCase.assertNumElements(points, 1);
            testCase.verifyEqual([points.XData(:) points.YData(:)], calibration(:, pair), AbsTol=1e-12);
            testCase.verifyTrue(startsWith(string(shown.XLabel.String), "LV" + string(pair(1)) + " ("));
            testCase.verifyTrue(startsWith(string(shown.YLabel.String), "LV" + string(pair(2)) + " ("));
        end

        function verifyEllipse(testCase, curve, calibration, pair, confidence)
            % Every point of the curve is at the Hotelling T² limit of the two
            % components for a new sample, 2(n²-1)/(n(n-2))·F(confidence; 2, n-2),
            % from the mean and covariance of the calibration scores. The F
            % quantile with 2 numerator degrees of freedom has the closed
            % form (m/2)·((1-p)^(-2/m) - 1).
            n = size(calibration, 1);
            selected = calibration(:, pair);
            offset = [curve.XData(:) curve.YData(:)] - mean(selected, 1);
            distance = sum((offset / cov(selected)) .* offset, 2);
            limit = (n^2 - 1) / n * ((1 - confidence)^(-2 / (n - 2)) - 1);
            testCase.verifyGreaterThan(numel(distance), 50);
            testCase.verifyEqual(distance, repmat(limit, size(distance)), RelTol=1e-8);
        end
    end
end

function [model, X, y, Xtest, ytest] = plsFixture()
    % 24 calibration and 10 test rows, 6 variables, one response, 3 LVs.
    t = (1:24).';
    probe = (2.5:2:20.5).';
    X = fixtureSpectra(t);
    y = fixtureResponse(X, t);
    Xtest = fixtureSpectra(probe);
    ytest = fixtureResponse(Xtest, probe);
    model = patworks.regression.PLS(NumComponents=3).fit(X, y);
end

function X = fixtureSpectra(t)
    X = [sin(t/3), cos(t/5), t/24, sin(t/7), cos(t/2), sin(t/11).^2];
end

function y = fixtureResponse(X, t)
    y = 2*X(:, 1) - X(:, 2) + 0.5*X(:, 5) + 0.04*cos(3*t);
end

function [model, X, Y] = twoResponseFixture()
    t = (1:24).';
    X = [sin(t/3), cos(t/5), t/24, sin(t/7)];
    Y = [2*X(:, 1) - X(:, 2) + 0.04*cos(t), X(:, 3) + 0.2*X(:, 4) + 0.02*sin(2*t)];
    model = patworks.regression.PLS(NumComponents=2).fit(X, Y);
end

function text = titleOf(shownFigure)
    shown = findobj(shownFigure, 'Type', 'axes');
    text = string(shown(1).Title.String);
end

function text = yLabelOf(shownFigure)
    shown = findobj(shownFigure, 'Type', 'axes');
    text = string(shown(1).YLabel.String);
end
