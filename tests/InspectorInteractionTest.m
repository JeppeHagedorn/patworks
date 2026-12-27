classdef InspectorInteractionTest < matlab.unittest.TestCase
    %InspectorInteractionTest - SpectralData input, diagnostics table,
    %   diagnostic scatter and the selection shared by the inspector views

    properties
        Data
        Model
    end

    methods (TestMethodSetup)
        function makeData(testCase)
            [testCase.Data, testCase.Model] = InspectorInteractionTest.synthetic();
            before = findall(groot, 'Type', 'figure');
            testCase.addTeardown(@() delete(setdiff(findall(groot, 'Type', 'figure'), before)));
        end
    end

    methods (Test)
        function spectralDataIsSplitByRole(testCase)
            d = testCase.Data;
            inspector = patworks.inspector.PLSInspector(testCase.Model, d);
            calibration = d.role("calibration");
            test = d.role("test");

            testCase.verifyEqual(inspector.NumSamples, struct('train', 20, 'test', 10));
            testCase.verifyEqual(inspector.Axis, d.Axis);
            testCase.verifyEqual(inspector.getDataset("train").X, calibration.X);
            testCase.verifyEqual(inspector.getDataset("test").Y, test.Y);
            testCase.verifyEqual(inspector.getDataset("test").SampleIDs, string(test.SampleID));
            testCase.verifyEqual(inspector.getDataset("test").DataRows, (21:30).');
            testCase.verifyEqual(inspector.ResponseNames, "Conc");

            numeric = patworks.inspector.PLSInspector(testCase.Model, calibration.X, calibration.Y, ...
                XTest=test.X, YTest=test.Y);
            testCase.verifyEqual(inspector.RMSETest, numeric.RMSETest, AbsTol=1e-12);
        end

        function spectralDataInputsAreChecked(testCase)
            d = testCase.Data;
            testCase.verifyError(@() patworks.inspector.PLSInspector(testCase.Model, d, d.Y), ...
                "patworks:inspector:ResponsesInData");
            testCase.verifyError(@() patworks.inspector.PLSInspector(testCase.Model, ...
                d.role("calibration"), XTest=d.role("test").X), "patworks:inspector:MixedInputs");
            testCase.verifyError(@() patworks.inspector.PLSInspector(testCase.Model, d, ...
                XTest=d.role("test")), "patworks:inspector:CohortTwice");
            y = d.Y; y(25) = NaN;
            missing = patworks.SpectralData(d.X, Axis=d.Axis, Y=y, Samples=d.Samples);
            testCase.verifyError(@() patworks.inspector.PLSInspector(testCase.Model, missing), ...
                "patworks:inspector:MissingReferences");
            samples = d.Samples; samples.Role(:) = "transfer";
            noCalibration = patworks.SpectralData(d.X, Y=d.Y, Samples=samples);
            testCase.verifyError(@() patworks.inspector.PLSInspector(testCase.Model, noCalibration), ...
                "patworks:inspector:NoCalibration");
            samples = d.Samples; samples.Role(29:30) = "transfer";
            extra = patworks.SpectralData(d.X, Y=d.Y, Samples=samples);
            inspector = testCase.verifyWarning(@() patworks.inspector.PLSInspector(testCase.Model, extra), ...
                "patworks:inspector:RolesLeftOut");
            testCase.verifyEqual(inspector.NumSamples.test, 8);
        end

        function diagnosticsMatchIndependentCalculations(testCase)
            d = testCase.Data;
            calibration = d.role("calibration");
            test = d.role("test");
            inspector = patworks.inspector.PLSInspector(testCase.Model, d);

            T = diagnostics(inspector);

            testCase.verifyEqual(height(T), 30);
            testCase.verifyEqual(T.Cohort, [repmat("train", 20, 1); repmat("test", 10, 1)]);
            testCase.verifyEqual(T.SampleID, string(d.SampleID));
            testCase.verifyEqual(T.DataRow, (1:30).');
            testCase.verifyEqual(T.Batch, d.Samples.Batch);
            testCase.verifyEqual(T.Measured, d.Y);
            testCase.verifyEqual(T.Predicted(21:30), predict(testCase.Model, test.X), AbsTol=1e-10);
            testCase.verifyEqual(T.Residual, T.Measured - T.Predicted, AbsTol=1e-12);
            influence = patworks.inspector.regressionInfluence(testCase.Model, calibration.X, calibration.Y);
            testCase.verifyEqual(T.CooksDistance(1:20), influence.CooksDistance(:, 1, end), AbsTol=1e-10);
            leverage = fit(patworks.outliers.Leverage(testCase.Model), calibration.X);
            testCase.verifyEqual(T.Leverage(1:20), reshape(predictResiduals(leverage, calibration.X), [], 1), AbsTol=1e-10);
            testCase.verifyTrue(all(isnan(T.CooksDistance(21:30))));
            testCase.verifyTrue(all(isnan(T.Leverage(21:30))));
            hotelling = fit(patworks.outliers.HotellingT2(testCase.Model), calibration.X);
            testCase.verifyEqual(T.T2(21:30), reshape(predictResiduals(hotelling, test.X), [], 1), AbsTol=1e-10);
            scores = testCase.Model.transform(test.X);
            testCase.verifyEqual([T.LV1(21:30) T.LV2(21:30)], scores(:, 1:2), AbsTol=1e-10);
        end

        function pcaDiagnosticsCarryResponsesAndSampleColumns(testCase)
            d = testCase.Data;
            model = fit(patworks.decomposition.PCA(NumComponents=3), d.role("calibration"));
            inspector = patworks.inspector.PCAInspector(model, d);

            T = diagnostics(inspector);

            testCase.verifyEqual(string(T.Properties.VariableNames(1:10)), ...
                ["Cohort" "CohortRow" "SampleID" "DataRow" "PC1" "PC2" "PC3" "T2" "Q" "Conc"]);
            testCase.verifyTrue(all(ismember(["Role" "Batch"], string(T.Properties.VariableNames))));
        end
    end

    methods (Test)
        function axisLabelFollowsTheUnits(testCase)
            label = @patworks.inspector.internal.spectralAxisLabel;
            testCase.verifyEqual(label("nm"), "Wavelength (nm)");
            testCase.verifyEqual(label('um'), "Wavelength (um)");
            for units = ["cm-1" "cm^-1" "cm⁻¹" "1/cm"]
                testCase.verifyEqual(label(units), "Wavenumber (cm⁻¹)", units);
            end
            testCase.verifyEqual(label("Raman shift (cm-1)"), "Raman shift (cm-1)");
            testCase.verifyEqual(label("ppm"), "Axis value (ppm)");
            testCase.verifyEqual(label(""), "");
            testCase.verifyEqual(label([]), "");
            testCase.verifyEqual(label(string(missing)), "");
        end

        function schemaWithUnitsIsInspectedFromSpectralData(testCase)
            % The fitted schema holds the axis units, so the inspector has
            % to hand them to the preprocessing as fit and predict do.
            d = testCase.withUnits();
            model = fit(patworks.Pipeline({patworks.io.FeatureSchema(), ...
                patworks.regression.PLS(NumComponents=2)}), d.role("calibration"));
            inspector = patworks.inspector.PLSInspector(model, d);
            testCase.verifyEqual(inspector.Metadata.XAxisUnits, "nm");
            testCase.verifyEqual(inspector.getPredictions("test"), predict(model, d.role("test")), AbsTol=1e-12);
        end
    end

    methods (Test, TestTags = {'Graphics'})
        function spectralAxesNameTheirUnit(testCase)
            d = testCase.withUnits();
            cal = d.role("calibration");
            model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.regression.PLS(NumComponents=2)}), cal);
            inspector = patworks.inspector.PLSInspector(model, d);
            figures = inspector.inspect(["train" "test"], Visible="off");
            for view = ["loadings_x" "loadings_weights" "loadings_rotations" ...
                    "regression_coefficients" "raw_spectra" "preprocessed_spectra"]
                testCase.verifyEqual(xLabelsOf(figures.(view)), "Wavelength (nm)", view);
            end
            % The same inspection: residuals against the prediction, and the
            % leverage that leaves out the 1/n of the Diagnostics window.
            testCase.verifyEqual(xLabelsOf(figures.residuals), "Predicted");
            testCase.verifyEqual(xLabelsOf(figures.distances_leverage_studentized), ...
                "Score leverage (without 1/n)");

            pca = fit(patworks.decomposition.PCA(NumComponents=2), cal);
            inspector = patworks.inspector.PCAInspector(pca, d);
            shown = inspector.createLatentLoadingsFigure(1:2, Visible="off");
            testCase.verifyEqual(xLabelsOf(shown), "Wavelength (nm)");
            shown = inspector.createLatentLoadingsFigure(1, XLabel="Channel", Visible="off");
            testCase.verifyEqual(xLabelsOf(shown), "Channel");

            % An axis of the caller's own does not get the units of the data.
            inspector = patworks.inspector.PCAInspector(pca, d, Axis=1e7./d.Axis);
            shown = inspector.createLatentLoadingsFigure(1, Visible="off");
            testCase.verifyEqual(xLabelsOf(shown), "Spectral Variable");

            % Matrices: the units come from Metadata, and only coordinates
            % get them, not variable numbers.
            meta = struct('XAxisUnits', "cm-1");
            inspector = patworks.inspector.PCAInspector(pca, cal.X, Axis=1e7./d.Axis, Metadata=meta);
            shown = inspector.createLatentLoadingsFigure(1, Visible="off");
            testCase.verifyEqual(xLabelsOf(shown), "Wavenumber (cm⁻¹)");
            inspector = patworks.inspector.PCAInspector(pca, cal.X, Metadata=meta);
            shown = inspector.createLatentLoadingsFigure(1, Visible="off");
            testCase.verifyEqual(xLabelsOf(shown), "Spectral Variable");
        end

        function errorAxesNameTheResponseUnitAndLimitsTheirLevel(testCase)
            d = testCase.Data;
            d = patworks.SpectralData(d.X, Axis=d.Axis, Y=d.Y, ResponseNames="Conc", ...
                ResponseUnits="mg", Samples=d.Samples);
            inspector = patworks.inspector.PLSInspector(testCase.Model, d);
            testCase.verifyEqual(inspector.ResponseUnits, "mg");
            figures = inspector.inspect(["train" "test"], Visible="off");
            testCase.verifyEqual(xLabelsOf(figures.predicted_vs_actual), "Reference (mg)");
            testCase.verifyEqual(xLabelsOf(figures.residuals), "Predicted (mg)");
            testCase.verifyEqual(xLabelsOf(figures.residual_distribution), "Reference − predicted (mg)");
            testCase.verifyEqual(xLabelsOf(figures.distances_q_y_residuals), "Reference − predicted (mg)");
            for view = ["residuals" "qq_plot"; "Reference − predicted (mg)" "Reference − predicted, ordered (mg)"]
                shown = findobj(figures.(view(1)), 'Type', 'axes');
                labels = unique(arrayfun(@(ax) string(ax.YLabel.String), shown));
                testCase.verifyEqual(labels, view(2), view(1));
            end

            % Lines that no legend names carry their level themselves.
            labelsOf = @(view, tag) sort(string(get(findall(figures.(view), 'Tag', tag), {'Label'})));
            testCase.verifyEqual(labelsOf("distances_hotelling_q", 'PATworksDistanceYLimit'), "95 % limit");
            testCase.verifyEqual(labelsOf("distances_q_y_residuals", 'PATworksDistanceYLimit'), "95 % limit");
            view = "distances_leverage_studentized";
            testCase.verifyEqual(labelsOf(view, 'PATworksDistanceXLimit'), "95 % limit (percentile)");
            testCase.verifyEqual(labelsOf(view, 'PATworksDistanceYLimit'), ...
                [""; "95 % limit (percentile of |residuals|)"]);

            % Matrices: the unit comes from Metadata; a wrong number is no unit.
            cal = d.role("calibration");
            inspector = patworks.inspector.PLSInspector(testCase.Model, cal.X, cal.Y, ...
                Metadata=struct('ResponseUnits', "g/L"));
            testCase.verifyEqual(inspector.ResponseUnits, "g/L");
            inspector = patworks.inspector.PLSInspector(testCase.Model, cal.X, cal.Y, ...
                Metadata=struct('ResponseUnits', ["g/L" "mg"]));
            testCase.verifyEqual(inspector.ResponseUnits, "");
        end

        function diagnosticViewDrawsTheChosenColumns(testCase)
            inspector = patworks.inspector.PLSInspector(testCase.Model, testCase.Data);
            testCase.addTeardown(@() inspector.closeFigures());
            T = diagnostics(inspector);

            fig = inspector.showDiagnostic(Visible="off", ShowControls=true);

            ax = findobj(fig, 'Type', 'axes');
            testCase.verifyEqual(string(ax.XLabel.String), "Score leverage (without 1/n)");
            testCase.verifyEqual(string(ax.YLabel.String), "Cook's distance");
            points = findobj(ax, 'Type', 'scatter');
            testCase.verifyEqual(sort(points.XData(:)), sort(T.Leverage(1:20)), AbsTol=1e-12);
            testCase.verifyNotEmpty(findall(ax, 'Tag', 'PATworksDiagnosticLimit'));
            testCase.verifySubstring(string(ax.Subtitle.String), "10 test");

            inspector.setDiagnosticAxes(fig, X="LV1", Y="LV2", ColorBy="Batch");
            ax = findobj(fig, 'Type', 'axes');
            shown = findall(ax, 'Type', 'scatter');
            testCase.verifyEqual(sum(arrayfun(@(h) numel(h.XData), shown)), 30);
            testCase.verifyEqual(string(findobj(fig, 'Tag', 'PATworksDiagnosticX').String( ...
                findobj(fig, 'Tag', 'PATworksDiagnosticX').Value)), "LV1");
            legendText = string(findobj(fig, 'Type', 'legend').String);
            testCase.verifyTrue(all(ismember(["A" "B" "C"], legendText)));

            testCase.verifyError(@() inspector.setDiagnosticAxes(fig, X="Batch"), ...
                "patworks:inspector:UnknownDiagnostic");
            testCase.verifyError(@() inspector.showDiagnostic(Y="Nope", Visible="off"), ...
                "patworks:inspector:UnknownDiagnostic");
        end

        function selectionIsSharedByEveryView(testCase)
            inspector = patworks.inspector.PLSInspector(testCase.Model, testCase.Data);
            testCase.addTeardown(@() inspector.closeFigures());
            figures = inspector.inspect(["train" "test"], Visible="off");
            changes = 0;
            listener = addlistener(inspector, 'SelectionChanged', @(~, ~) count()); %#ok<NASGU>
            function count()
                changes = changes + 1;
            end

            inspector.select(["S3" "S24"]);

            selection = inspector.Selection;
            testCase.verifyEqual(selection.SampleID, ["S3"; "S24"]);
            testCase.verifyEqual(selection.Cohort, ["train"; "test"]);
            testCase.verifyEqual(selection.CohortRow, [3; 4]);
            testCase.verifyEqual(selection.DataRow, [3; 24]);
            testCase.verifyEqual(changes, 1);
            scores = inspector.getLatentScores("train");
            marks = findall(figures.scores_1, 'Tag', 'PATworksSelectionMark');
            testCase.verifyTrue(any(arrayfun(@(m) isequal(m.XData, scores(3, 1)) && ...
                isequal(m.YData, scores(3, 2)), marks)));
            for name = ["distances_hotelling_q" "predicted_vs_actual" "raw_spectra" "diagnostics"]
                testCase.verifyNotEmpty(findall(figures.(name), 'Tag', 'PATworksSelectionMark'), name);
            end

            inspector.setScoreComponents(figures.scores_1, [2 1]);
            marks = findall(figures.scores_1, 'Tag', 'PATworksSelectionMark');
            testCase.verifyTrue(any(arrayfun(@(m) isequal(m.XData, scores(3, 2)), marks)));

            inspector.clearSelection();
            testCase.verifyEmpty(inspector.Selection);
            testCase.verifyEmpty(findall(figures.raw_spectra, 'Tag', 'PATworksSelectionMark'));
            testCase.verifyError(@() inspector.select("nobody"), "patworks:inspector:UnknownSample");
        end

        function clickingSelectsTheNearestSample(testCase)
            inspector = patworks.inspector.PLSInspector(testCase.Model, testCase.Data);
            testCase.addTeardown(@() inspector.closeFigures());
            T = diagnostics(inspector);
            fig = inspector.showDiagnostic(Visible="off");
            ax = findobj(fig, 'Type', 'axes');

            inspector.pickAt(ax, [T.Leverage(5) T.CooksDistance(5)], "replace");
            testCase.verifyEqual(inspector.Selection.SampleID, "S5");
            inspector.pickAt(ax, [T.Leverage(7) T.CooksDistance(7)], "toggle");
            testCase.verifyEqual(inspector.Selection.SampleID, ["S5"; "S7"]);
            inspector.pickAt(ax, [T.Leverage(5) T.CooksDistance(5)], "toggle");
            testCase.verifyEqual(inspector.Selection.SampleID, "S7");
            far = [ax.XLim(2) + 10*diff(ax.XLim), ax.YLim(2)];
            inspector.pickAt(ax, far, "replace");
            testCase.verifyEmpty(inspector.Selection);

            inspector.select(Cohort="test", Rows=2);
            testCase.verifyEqual(inspector.Selection.SampleID, "S22");
            inspector.select("S1", Add=true);
            testCase.verifyEqual(sort(inspector.Selection.SampleID), ["S1"; "S22"]);
        end

        function spectraTracesCanBePicked(testCase)
            inspector = patworks.inspector.PCAInspector( ...
                fit(patworks.decomposition.PCA(NumComponents=2), testCase.Data.role("calibration")), ...
                testCase.Data);
            testCase.addTeardown(@() inspector.closeFigures());
            figures = inspector.inspectSpectra("train", Visible="off");
            ax = findobj(figures.raw_spectra, 'Type', 'axes');
            X = inspector.getDataset("train").X;
            [~, peak] = max(X(:, 16));

            inspector.pickAt(ax, [testCase.Data.Axis(16) X(peak, 16)], "replace");

            testCase.verifyEqual(inspector.Selection.CohortRow, peak);
            marks = findall(figures.raw_spectra, 'Tag', 'PATworksSelectionMark');
            testCase.verifyEqual(marks.YData(1:40), X(peak, :), AbsTol=1e-12);
        end

        function sampleColumnsColourTheStandardViews(testCase)
            inspector = patworks.inspector.PLSInspector(testCase.Model, testCase.Data);
            testCase.addTeardown(@() inspector.closeFigures());

            figures = inspector.inspect(["train" "test"], ColorBy="Batch", Visible="off");

            testCase.verifyTrue(isgraphics(figures.scores_1, 'figure'));
            testCase.verifyError(@() inspector.inspect("train", ColorBy="Nope", Visible="off"), ...
                "patworks:inspector:InvalidColors");
        end

        function inspectChoosesTheInspector(testCase)
            d = testCase.Data;
            pls = patworks.inspect(testCase.Model, d, Visible="off");
            testCase.addTeardown(@() pls.closeFigures());
            testCase.verifyClass(pls, 'patworks.inspector.PLSInspector');
            testCase.verifyEqual(pls.NumSamples, struct('train', 20, 'test', 10));

            pca = patworks.inspect(fit(patworks.decomposition.PCA(NumComponents=2), ...
                d.role("calibration")), d, Visible="off");
            testCase.addTeardown(@() pca.closeFigures());
            testCase.verifyClass(pca, 'patworks.inspector.PCAInspector');

            mlr = fit(patworks.regression.MLR(), d.role("calibration").X(:, 1:3), d.role("calibration").Y);
            testCase.verifyError(@() patworks.inspect(mlr, d, Visible="off"), ...
                "patworks:estimator:UnsupportedModel");
        end

        function cohortsKeepTheirStyleInEveryView(testCase)
            % Without ColorBy, calibration is blue circles and test orange
            % squares in every view that shows both; the spectra get a legend.
            inspector = patworks.inspector.PLSInspector(testCase.Model, testCase.Data);
            testCase.addTeardown(@() inspector.closeFigures());
            figures = inspector.inspect(["train" "test"], Visible="off");
            S = patworks.plotting.Style;
            blue = patworks.plotting.internal.colorRgb(S.DatasetColors.train);
            orange = patworks.plotting.internal.colorRgb(S.DatasetColors.test);

            testCase.verifyFalse(isfield(figures, 'scores_2'));
            % Leverage and Cook's distance (the default axes) exist for the
            % train rows only; scores show both cohorts.
            inspector.setDiagnosticAxes(figures.diagnostics, X="LV1", Y="LV2");
            views = ["scores_1" "distances_hotelling_q" "distances_q_y_residuals" ...
                "predicted_vs_actual" "residuals" "qq_plot" "diagnostics"];
            for view = views
                points = findall(figures.(view), 'Type', 'scatter');
                markers = string(get(points, 'Marker'));
                calibration = points(markers == "o");
                test = points(markers == "square");
                testCase.assertNotEmpty(calibration, view);
                testCase.assertNotEmpty(test, view);
                testCase.verifyEqual(double(calibration(1).CData), blue, view, AbsTol=1e-3);
                testCase.verifyEqual(double(test(1).CData), orange, view, AbsTol=1e-3);
            end
            for view = ["distances_leverage_studentized" "distances_cooks"]
                points = findall(figures.(view), 'Type', 'scatter');
                testCase.verifyEqual(unique(string(get(points, 'Marker'))), "o", view);
            end

            lgd = findall(figures.raw_spectra, 'Type', 'legend');
            testCase.assertNumElements(lgd, 1);
            testCase.verifyTrue(all(ismember(["Train" "Test"], string(lgd.String))));
            keys = findall(figures.raw_spectra, 'Tag', 'PATworksCohortKey');
            testCase.verifyNumElements(keys, 2);
        end
    end

    methods (Access = private)
        function d = withUnits(testCase)
            % The synthetic data with a named wavelength axis.
            d = testCase.Data;
            d = patworks.SpectralData(d.X, Axis=d.Axis, AxisName="Wavelength", AxisUnits="nm", ...
                Y=d.Y, Samples=d.Samples);
        end
    end

    methods (Static)
        function [d, model] = synthetic()
            % Two bands, one of them the response; 20 calibration and 10
            % test rows; a Batch column for colouring.
            stream = RandStream('twister', 'Seed', 3);
            n = 30;
            axis = 1000 + (1:40);
            t = linspace(0, 1, 40);
            conc = rand(stream, n, 1);
            other = rand(stream, n, 1);
            X = conc*exp(-((t - 0.4)/0.08).^2) + other*exp(-((t - 0.7)/0.1).^2) + ...
                0.01*randn(stream, n, 40);
            samples = table([repmat("calibration", 20, 1); repmat("test", 10, 1)], ...
                repmat(["A"; "B"; "C"], 10, 1), 'VariableNames', {'Role', 'Batch'});
            d = patworks.SpectralData(X, Axis=axis, Y=conc, ResponseNames="Conc", ...
                Samples=samples, SampleIDs="S" + string(1:n));
            model = fit(patworks.regression.PLS(NumComponents=2), d.role("calibration"));
        end
    end
end

function labels = xLabelsOf(shownFigure)
    % The different x labels of the axes of a figure.
    shown = findobj(shownFigure, 'Type', 'axes');
    labels = unique(arrayfun(@(ax) string(ax.XLabel.String), shown));
end
