classdef PlotApiGroupCTest < matlab.unittest.TestCase
    %PlotApiGroupCTest - patworks.plot: selection, screening, uncertainty,
    %   comparison, transfer, classification, design and multiway plots

    properties
        Data
        Classes
        ClassX
        ClassLabels
    end

    methods (TestClassSetup)
        function setup(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
            stream = RandStream('mt19937ar', 'Seed', 3);
            n = 30; axis = 1000:10:1490;
            concentration = linspace(1, 10, n).' + 0.2*randn(stream, n, 1);
            peak = exp(-((axis - 1250)/40).^2);
            X = concentration * peak + 0.5 + 0.05*randn(stream, n, numel(axis));
            role = repmat("calibration", n, 1); role(21:end) = "test";
            samples = table("S" + string(1:n).', role, mod((1:n).', 3) + 1, ...
                'VariableNames', {'SampleID', 'Role', 'Batch'});
            testCase.Data = patworks.SpectralData(X, Axis=axis, AxisName="Wavelength", ...
                AxisUnits="nm", Y=concentration, ResponseNames="API", ResponseUnits="mg", ...
                Samples=samples, Name="synthetic");

            % Three well separated classes of ten spectra each.
            centres = [exp(-((axis - 1100)/50).^2); exp(-((axis - 1250)/50).^2); ...
                exp(-((axis - 1400)/50).^2)];
            labels = repelem(["a"; "b"; "c"], 10);
            index = repelem((1:3).', 10);
            classX = centres(index, :) + 0.03*randn(stream, 30, numel(axis));
            testCase.ClassX = classX;
            testCase.ClassLabels = labels;
            testCase.Classes = patworks.SpectralData(classX, Axis=axis, AxisName="Wavelength", ...
                AxisUnits="nm", Samples=table("K" + string(1:30).', labels, ...
                'VariableNames', {'SampleID', 'Class'}), Name="classes");
        end
    end

    methods (TestMethodSetup)
        function closeFigures(testCase)
            before = findall(groot, 'Type', 'figure');
            testCase.addTeardown(@() delete(setdiff(findall(groot, 'Type', 'figure'), before)));
        end
    end

    methods (Test)
        % ---------------------------------------------------------------- regions
        function regionsFromAFittedSelector(testCase)
            d = testCase.Data;
            selector = patworks.preprocessing.IndexSelector(Features=[1:5, 20:24, 50]).fit(d.X);
            h = patworks.plot.regions(selector, d, Visible="off");
            testCase.verifyClass(h, 'patworks.plot.Plot');
            testCase.verifyEqual(h.Data.FirstIndex, [1; 20; 50]);
            testCase.verifyEqual(h.Data.LastIndex, [5; 24; 50]);
            testCase.verifyEqual(h.Data.Low, [1000; 1190; 1490]);
            testCase.verifyEqual(h.Data.High, [1040; 1230; 1490]);
            testCase.verifyEqual(h.Data.NumVariables, [5; 5; 1]);
            testCase.verifyEqual(h.Info.NumSelected, 11);
            testCase.verifyEqual(h.Info.MeanSpectrum, mean(d.X, 1), AbsTol=1e-12);
            testCase.verifyEqual(numel(h.Graphics.Regions), 3);
            % Bands run half a step beyond each selected variable, clipped to the axis.
            testCase.verifyEqual(h.Graphics.Regions(1).Value, [1000 1045], AbsTol=1e-12);
            testCase.verifyEqual(h.Graphics.Regions(3).Value, [1485 1490], AbsTol=1e-12);
            blue = patworks.plotting.internal.colorRgb("#4E79A7");
            testCase.verifyEqual(h.Graphics.Regions(1).FaceColor, blue, AbsTol=1e-3);
            testCase.verifyEqual(string(h.Axes.XLabel.String), "Wavelength (nm)");
            testCase.verifyEqual(numel(h.Graphics.Legend.String), 2);
            testCase.verifyTrue(any(contains(string(h.Axes.Subtitle.String), "IndexSelector")));
        end

        function regionsComposePipelineSelectorsAndMasks(testCase)
            d = testCase.Data;
            pipe = patworks.Pipeline({patworks.preprocessing.IndexSelector(Features=11:40), ...
                patworks.preprocessing.IndexSelector(Features=1:10)}).fit(d);
            h = patworks.plot.regions(pipe, d, Visible="off");
            testCase.verifyEqual(find(h.Info.SupportMask), 11:20);
            testCase.verifyEqual([h.Data.FirstIndex h.Data.LastIndex], [11 20]);

            mask = false(1, 50); mask([3 4 30]) = true;
            fromMask = patworks.plot.regions(mask, d, Visible="off");
            testCase.verifyEqual(height(fromMask.Data), 2);
            testCase.verifyError(@() patworks.plot.regions(true(1, 7), d, Visible="off"), ...
                'patworks:plot:SupportSize');
            testCase.verifyError(@() patworks.plot.regions(struct('x', 1), d, Visible="off"), ...
                'patworks:plot:NoSelection');
        end

        function regionsReadIntervalSearchResults(testCase)
            d = testCase.Data;
            mask = false(1, 50); mask(21:30) = true;
            result = struct('SupportMask', mask, 'BestIntervalIndex', 3, 'BestNumComponents', 2, ...
                'BestScore', 0.5, 'Scoring', "rmse");
            h = patworks.plot.regions(result, d, Visible="off");
            testCase.verifyEqual(h.Info.Intervals, 3);
            testCase.verifyEqual(h.Info.NumComponents, 2);
            card = string(h.Graphics.Metrics.String);
            testCase.verifyTrue(any(contains(card, "RMSECV 0.5 mg")));
            testCase.verifyTrue(any(contains(card, "2 LV")));
            testCase.verifyTrue(any(contains(string(h.Axes.Subtitle.String), "interval 3")));

            cal = d.role("calibration");
            search = patworks.modelSelection.intervalPLSSearch(cal.X, cal.Y, Width=10, ...
                Components=1:2, FoldIDs=mod((0:19).', 4) + 1, NJobs=1);
            fromSearch = patworks.plot.regions(search, cal, Visible="off");
            testCase.verifyEqual(fromSearch.Info.SupportMask, logical(search.SupportMask));
            testCase.verifyEqual(fromSearch.Info.NumSelected, numel(search.SelectedIndices));
        end

        % -------------------------------------------------------------- screening
        function screeningMarksParetoChosenAndLimits(testCase)
            result = screeningResult();
            h = patworks.plot.screening(result, Units="mg", Visible="off");
            testCase.verifyEqual(height(h.Data), 5);               % the failed model is left out
            testCase.verifyEqual(h.Data.ModelID, [1; 2; 3; 4; 6]);
            testCase.verifyEqual(h.Data.Ratio, h.Data.RMSECV ./ h.Data.RMSEC, RelTol=1e-12);
            testCase.verifyEqual(h.Info.ChosenModelID, 2);
            testCase.verifyEqual(h.Data.IsChosen, h.Data.ModelID == 2);
            testCase.verifyEqual(h.Info.ParetoModelIDs, [2; 1]);    % sorted by RMSECV
            testCase.verifyEqual(h.Info.NumFailed, 1);
            coral = patworks.plotting.internal.colorRgb(patworks.plotting.Style.ThresholdColor);
            testCase.verifyEqual(numel(h.Graphics.Limits), 2);
            testCase.verifyEqual(h.Graphics.Limits(1).Value, 0.6);
            testCase.verifyEqual(h.Graphics.Limits(2).Value, 1.25);
            testCase.verifyEqual(h.Graphics.Limits(1).Color, coral, AbsTol=1e-3);
            testCase.verifyEqual(string(h.Axes.XLabel.String), "RMSECV (mg)");
            entries = string(h.Graphics.Legend.String);
            testCase.verifyTrue(all(ismember(["1 LV", "2 LV", "3 LV", "Chosen (#2)"], entries)));
            testCase.verifyTrue(any(startsWith(entries, "Pareto front")));
            % Up to ten entries: the legend sits beside the axes, not on the cloud or the card.
            testCase.verifyEqual(string(h.Graphics.Legend.Location), "eastoutside");
            testCase.verifyEqual(h.Info.ColorKind, "categorical");

            byError = patworks.plot.screening(result, ColorBy="RMSEC", Visible="off");
            testCase.verifyEqual(byError.Info.ColorKind, "continuous");
            testCase.verifyEqual(byError.Data.Color, byError.Data.RMSEC);
            testCase.verifyError(@() patworks.plot.screening(result, ColorBy="R2CV", Visible="off"), ...
                'patworks:plot:ColorBy');
            testCase.verifyError(@() patworks.plot.screening(struct('x', 1), Visible="off"), ...
                'patworks:plot:ScreeningResult');
        end

        % -------------------------------------------------------------- bootstrap
        function bootstrapDrawsPointwiseAndSimultaneousBands(testCase)
            cal = testCase.Data.role("calibration");
            result = patworks.modelSelection.bootstrapPLS(2, cal.X, cal.Y, NumBootstraps=50, ...
                Method="percentile", Seed=1, NJobs=1, ...
                Metadata=struct('XAxis', cal.Axis, 'XAxisUnits', "nm"));
            h = patworks.plot.bootstrap(result, cal, Visible="off");
            testCase.verifyEqual(h.Info.Quantity, "VIP");
            testCase.verifyEqual(h.Data.Axis, cal.Axis(:));
            testCase.verifyEqual(h.Data.Estimate, result.VIP.Original(:, 1), AbsTol=1e-12);
            testCase.verifyEqual(h.Data.Lower, result.VIP.Lower(:, 1), AbsTol=1e-12);
            testCase.verifyEqual(h.Data.SimultaneousUpper, result.VIP.SimultaneousUpper(:, 1), AbsTol=1e-12);
            testCase.verifyEqual(h.Data.Significant, result.VIP.Lower(:, 1) > 1);
            coral = patworks.plotting.internal.colorRgb(patworks.plotting.Style.ThresholdColor);
            testCase.verifyEqual(h.Graphics.Reference.Value, 1);
            testCase.verifyEqual(h.Graphics.Reference.Color, coral, AbsTol=1e-3);
            testCase.verifyEqual(numel(h.Graphics.Legend.String), 4);
            testCase.verifyEqual(string(h.Axes.XLabel.String), "Wavelength (nm)");

            coefficients = patworks.plot.bootstrap(result, Quantity="coefficients", ...
                Bands="simultaneous", Visible="off");
            block = result.RegressionCoefficients;
            testCase.verifyEmpty(coefficients.Graphics.Pointwise);
            testCase.verifyEqual(coefficients.Graphics.Reference.Value, 0);
            testCase.verifyEqual(coefficients.Data.Significant, ...
                block.SimultaneousLower(:, 1) > 0 | block.SimultaneousUpper(:, 1) < 0);
            testCase.verifyEqual(coefficients.Data.Axis, cal.Axis(:));
            testCase.verifyEqual(string(coefficients.Axes.XLabel.String), "Axis (nm)");
            testCase.verifyError(@() patworks.plot.bootstrap(struct('x', 1), Visible="off"), ...
                'patworks:plot:BootstrapResult');
        end

        % ------------------------------------------------------------- comparison
        function comparisonUsesThePairedSummary(testCase)
            [a, b] = pairedTables();
            result = patworks.metrics.pairedModelComparison(a, b, ModelNames=["PLS", "SVR"], ...
                NumBootstraps=200, BootstrapUnit="batch");
            h = patworks.plot.comparison(result, Units="mg", Visible="off");
            testCase.verifyEqual(h.Data.ErrorA, abs(a.Predicted - a.Observed), AbsTol=1e-12);
            testCase.verifyEqual(h.Data.ErrorB, abs(b.Predicted - b.Observed), AbsTol=1e-12);
            rmseA = sqrt(mean((a.Predicted - a.Observed).^2));
            rmseB = sqrt(mean((b.Predicted - b.Observed).^2));
            testCase.verifyEqual(h.Info.RMSEA, rmseA, RelTol=1e-12);
            testCase.verifyEqual(h.Info.DeltaRMSE, rmseB - rmseA, RelTol=1e-10);
            row = result.Intervals.Metric == "DeltaRMSE";
            testCase.verifyEqual(h.Info.DeltaRMSELower, result.Intervals.Lower(row));
            card = strjoin(reshape(string(h.Graphics.Metrics.String), 1, []), " ");
            testCase.verifySubstring(card, "] mg  ·  n = ");
            testCase.verifyEqual(string(h.Axes.XLabel.String), "PLS absolute error (mg)");
            testCase.verifyEqual(h.Axes.XLim, h.Axes.YLim);
            testCase.verifyLessThan(h.Axes.XLim(1), 0);     % an error of 0 is not on the frame
            testCase.verifyTrue(any(contains(string(h.Graphics.Metrics.String), "ΔRMSE")));

            groups = patworks.plot.comparison(result, View="groups", Visible="off");
            testCase.verifyEqual(groups.Info.Level, "batch");
            testCase.verifyTrue(issorted(groups.Data.DeltaRMSE));
            for k = 1:height(groups.Data)
                rows = a.Batch == groups.Data.Group(k);
                expected = sqrt(mean((b.Predicted(rows) - b.Observed(rows)).^2)) - ...
                    sqrt(mean((a.Predicted(rows) - a.Observed(rows)).^2));
                testCase.verifyEqual(groups.Data.DeltaRMSE(k), expected, AbsTol=1e-12);
            end
            testCase.verifyError(@() patworks.plot.comparison(result, Response="nope", Visible="off"), ...
                'patworks:plot:ComparisonResponse');
        end

        % --------------------------------------------------------------- transfer
        function transferPairsBySampleIDAndReportsReduction(testCase)
            [primary, secondary, transferred, Xp, Xs] = transferSets(testCase.Data);
            h = patworks.plot.transfer(primary, secondary, transferred, Visible="off");
            testCase.verifyEqual(h.Info.Pairing, "SampleID");
            before = Xs - Xp;                          % rows of Xs are in primary order
            after = transferred.X - Xp;
            testCase.verifyEqual(h.Data.Series, ["before"; "after"]);
            testCase.verifyEqual(h.Data.Mean(1, :), mean(before, 1), AbsTol=1e-12);
            testCase.verifyEqual(h.Data.SD(2, :), std(after, 0, 1), AbsTol=1e-12);
            testCase.verifyEqual(h.Info.RMSBefore, sqrt(mean(before.^2, 'all')), RelTol=1e-12);
            testCase.verifyEqual(h.Info.Reduction, ...
                100 * (1 - sqrt(mean(after.^2, 'all')) / sqrt(mean(before.^2, 'all'))), RelTol=1e-10);
            testCase.verifyEqual(numel(h.Graphics.Lines), 2);
            testCase.verifyEqual(numel(h.Graphics.Legend.String), 2);
            testCase.verifyEqual(string(h.Axes.YLabel.String), "Signal difference");

            spectraView = patworks.plot.transfer(primary, secondary, View="spectra", Visible="off");
            testCase.verifyEqual(height(spectraView.Data), 2 * primary.NumSamples);
            testCase.verifyTrue(isnan(spectraView.Info.RMSAfter));
            testCase.verifyError(@() patworks.plot.transfer(primary, secondary.rows(1:3), Visible="off"), ...
                'patworks:plot:TransferPairs');
        end

        % ---------------------------------------------------------- classification
        function confusionCountsPLSDAPredictions(testCase)
            d = testCase.Classes;
            model = fit(patworks.classification.PLSDA(NumComponents=2), testCase.ClassX, testCase.ClassLabels);
            h = patworks.plot.confusion(model, d, Visible="off");
            predicted = string(model.predict(testCase.ClassX));
            truth = testCase.ClassLabels;
            classes = ["a"; "b"; "c"];
            expected = zeros(3);
            for i = 1:3
                for j = 1:3
                    expected(i, j) = nnz(truth == classes(i) & predicted == classes(j));
                end
            end
            testCase.verifyEqual(h.Info.Counts, expected);
            testCase.verifyEqual(h.Info.Accuracy, mean(truth == predicted), AbsTol=1e-12);
            testCase.verifyEqual(height(h.Data), 9);
            testCase.verifyEqual(h.Data.RowPercent(1), 100 * expected(1, 1) / 10, AbsTol=1e-12);
            testCase.verifyEqual(size(h.Graphics.Text), [3 3]);
            testCase.verifyEqual(string(h.Axes.XLabel.String), "Predicted class");
            testCase.verifyEqual(string(h.Graphics.Colorbar.Label.String), "Share of true class (%)");
        end

        function confusionKeepsClassesAbsentFromTheData(testCase)
            % Every sample is of one class and predicted as it: the other
            % model classes are an empty set difference that must still
            % stack as columns of the confusion matrix.
            d = testCase.Classes;
            model = fit(patworks.classification.PLSDA(NumComponents=2), testCase.ClassX, testCase.ClassLabels);
            predicted = string(model.predict(testCase.ClassX));
            only = testCase.ClassLabels == "a" & predicted == "a";
            testCase.assertGreaterThan(nnz(only), 0);
            h = patworks.plot.confusion(model, d.rows(only), Visible="off");
            testCase.verifyEqual(h.Info.TrueClasses, "a");
            testCase.verifyEqual(h.Info.PredictedClasses, ["a"; "b"; "c"]);
            testCase.verifyEqual(h.Info.Counts, [nnz(only) 0 0]);
            testCase.verifyEqual(h.Info.Accuracy, 1);
            testCase.verifyEqual(size(h.Graphics.Text), [1 3]);
        end

        function confusionShowsSamplesSIMCARejects(testCase)
            d = testCase.Classes;
            model = fit(patworks.classification.SIMCA(NumComponents=2), testCase.ClassX, testCase.ClassLabels);
            outlier = patworks.SpectralData([testCase.ClassX; 50*ones(1, d.NumVariables)], Axis=d.Axis, ...
                Samples=table(["K" + string(1:30).'; "OUT"], [testCase.ClassLabels; "a"], ...
                'VariableNames', {'SampleID', 'Class'}));
            h = patworks.plot.confusion(model, outlier, Visible="off");
            testCase.verifyGreaterThanOrEqual(h.Info.NumNotAssigned, 1);
            testCase.verifyEqual(h.Info.PredictedClasses(end), "Not assigned");
            testCase.verifyEqual(size(h.Info.Counts), [3 4]);
            testCase.verifyEqual(sum(h.Info.Counts, 'all'), 31);
            testCase.verifyError(@() patworks.plot.confusion(model, testCase.Data, Visible="off"), ...
                'patworks:plot:NoClass');
        end

        function classScoresForSIMCAUseTheDecisionRule(testCase)
            d = testCase.Classes;
            model = fit(patworks.classification.SIMCA(NumComponents=2), testCase.ClassX, testCase.ClassLabels);
            h = patworks.plot.classScores(model, d, LogScale="none", Visible="off");
            diagnostics = model.diagnostics(testCase.ClassX);
            testCase.verifyEqual(h.Data.DistanceA, ...
                max(diagnostics.ReducedQ(:, 1), diagnostics.ReducedT2(:, 1)), RelTol=1e-12);
            testCase.verifyEqual(h.Data.InB, diagnostics.Membership(:, 2));
            testCase.verifyEqual(h.Info.Limits, [1 1]);
            testCase.verifyEqual(h.Info.Classes, ["a" "b"]);
            testCase.verifyEqual(h.Info.NumOnlyA + h.Info.NumOnlyB + h.Info.NumBoth + h.Info.NumNeither, 30);
            coral = patworks.plotting.internal.colorRgb(patworks.plotting.Style.ThresholdColor);
            testCase.verifyEqual(numel(h.Graphics.Limits), 2);
            testCase.verifyEqual(h.Graphics.Limits(1).Color, coral, AbsTol=1e-3);
            testCase.verifyEqual(string(h.Axes.XLabel.String), "Reduced distance to a");
            logarithmic = patworks.plot.classScores(model, d, LogScale="all", Visible="off");
            decades = log10(logarithmic.Axes.XTick);
            testCase.verifyGreaterThan(numel(decades), 1);
            testCase.verifyEqual(decades, round(decades), AbsTol=1e-9);
            testCase.verifyEqual(logarithmic.Axes.YTick, logarithmic.Axes.XTick);
            testCase.verifyError(@() patworks.plot.classScores(model, d, Classes=["a" "zzz"], ...
                Visible="off"), 'patworks:plot:Classes');
        end

        function classScoresKeepEverySampleInsideTheAxes(testCase)
            % An overflowing distance is drawn on the upper edge, not left out.
            model = fit(patworks.classification.SIMCA(NumComponents=2), testCase.ClassX, testCase.ClassLabels);
            X = testCase.ClassX;
            X(1, :) = 1e200;                    % Q overflows to Inf
            d = patworks.SpectralData(X, Axis=testCase.Classes.Axis, Samples=testCase.Classes.Samples, Name="overflow");
            for scale = ["none" "all" "auto"]
                h = patworks.plot.classScores(model, d, LogScale=scale, Visible="off");
                testCase.addTeardown(@() close(h.Figure));
                testCase.verifyTrue(isinf(h.Data.DistanceA(1)), 'The data keeps the true distance.');
                testCase.verifyEqual(h.Info.NumOffScale, 1);
                xy = h.Info.Plotted;
                testCase.verifyTrue(all(isfinite(xy), 'all'));
                testCase.verifyTrue(all(xy(:, 1) >= h.Axes.XLim(1) & xy(:, 1) <= h.Axes.XLim(2)), scale);
                testCase.verifyTrue(all(xy(:, 2) >= h.Axes.YLim(1) & xy(:, 2) <= h.Axes.YLim(2)), scale);
                testCase.verifyTrue(h.Axes.XLim(1) < 1 && h.Axes.XLim(2) > 1, 'The class limit is shown.');
                testCase.verifyEqual(h.Axes.XLim, h.Info.AxisLimits);
            end
        end

        function classScoresForPLSDAUseCentroidDistances(testCase)
            d = testCase.Classes;
            model = fit(patworks.classification.PLSDA(NumComponents=2), testCase.ClassX, testCase.ClassLabels);
            h = patworks.plot.classScores(model, d, Classes=["c" "b"], LogScale="none", Visible="off");
            T = model.transform(testCase.ClassX);
            centroidC = model.Centroids(model.Classes == "c", :);
            testCase.verifyEqual(h.Data.DistanceA, sqrt(sum((T - centroidC).^2, 2)), AbsTol=1e-10);
            testCase.verifyEqual(h.Info.Kind, "PLSDA");
            testCase.verifyEmpty(h.Graphics.Limits);
            testCase.verifyEqual(h.Info.NumNearerA + h.Info.NumNearerB, 30);
        end

        % ------------------------------------------------------------------ design
        function designSpaceDrawsRunsAndTheSurface(testCase)
            schema = patworks.doe.FactorSchema(["Temperature", "pH"], Bounds=[20 80; 4 8], ...
                Units=["degC", ""]);
            plan = patworks.doe.design(schema, Family="full-factorial", CenterPoints=3, Randomize=false);
            z = plan.CodedRuns{:, :};
            y = 50 + 5*z(:, 1) - 3*z(:, 2);
            surface = patworks.doe.fitResponseSurface(schema, plan.PhysicalRuns, y);
            h = patworks.plot.designSpace(plan, surface, ResponseName="Yield", ResponseUnits="%", ...
                Visible="off");
            testCase.verifyEqual(height(h.Data), height(plan.PhysicalRuns));
            testCase.verifyEqual(h.Data.Temperature, plan.PhysicalRuns.Temperature);
            testCase.verifyEqual(h.Data.Replicates(plan.RunTypes == "center"), [3; 3; 3]);
            testCase.verifyEqual(h.Data.Predicted, y, AbsTol=1e-9);
            testCase.verifyEqual(h.Info.ResponseRange, [42 58], AbsTol=1e-9);
            testCase.verifyEqual(string(h.Axes.XLabel.String), "Temperature (degC)");
            testCase.verifyEqual(string(h.Axes.YLabel.String), "pH");
            testCase.verifyEqual(string(h.Graphics.Colorbar.Label.String), "Yield (%)");
            testCase.verifyEqual(numel(h.Graphics.Legend.String), 2);

            pointsOnly = patworks.plot.designSpace(plan, Visible="off");
            testCase.verifyEmpty(pointsOnly.Graphics.Surface);
            testCase.verifyEqual(pointsOnly.Info.NumPoints, ...
                size(unique([plan.PhysicalRuns{:, :}, double(plan.RunTypes == "center")], 'rows'), 1));
            testCase.verifyError(@() patworks.plot.designSpace(plan, Factors=["Temperature" "Nope"], ...
                Visible="off"), 'patworks:plot:DesignFactors');
        end

        % ---------------------------------------------------------------- multiway
        function multiwayLoadingsShowOneMode(testCase)
            stream = RandStream('mt19937ar', 'Seed', 11);
            A = abs(randn(stream, 6, 2)); B = abs(randn(stream, 5, 2)); C = abs(randn(stream, 12, 2));
            X = zeros(6, 5, 12);
            for r = 1:2
                X = X + reshape(kron(C(:, r), kron(B(:, r), A(:, r))), 6, 5, 12);
            end
            X = X + 0.01*randn(stream, size(X));
            model = patworks.multiway.PARAFAC(NumComponents=2,SampleMode=3).fit(X);
            h = patworks.plot.multiwayLoadings(model, Mode=2, Axis=300:20:380, ...
                AxisLabel="Emission (nm)", Visible="off");
            testCase.verifyEqual(h.Data.Loadings, model.Factors{2}.', AbsTol=1e-12);
            testCase.verifyEqual(h.Data.Component, [1; 2]);
            testCase.verifyEqual(numel(h.Graphics.Lines), 2);
            testCase.verifyEqual(string(h.Graphics.Legend.String), ["Component 1" "Component 2"]);
            testCase.verifyEqual(string(h.Axes.XLabel.String), "Emission (nm)");
            testCase.verifyEqual(h.Info.ModeSize, 5);

            byDefault = patworks.plot.multiwayLoadings(model, Visible="off");
            testCase.verifyEqual(byDefault.Info.Mode, 1);
            scores = patworks.plot.multiwayLoadings(model, Mode=3, Visible="off");
            testCase.verifyEqual(string(scores.Axes.Title.String), "Scores (mode 3)");
            tucker = patworks.multiway.Tucker(Ranks=[2 2 2],SampleMode=3).fit(X);
            fromTucker = patworks.plot.multiwayLoadings(tucker, Mode=1, Visible="off");
            testCase.verifyEqual(fromTucker.Data.Loadings, tucker.Factors{1}.', AbsTol=1e-12);
            testCase.verifyError(@() patworks.plot.multiwayLoadings(model, Mode=4, Visible="off"), ...
                'patworks:plot:Mode');
        end

        % --------------------------------------------------------------- contract
        function parentDrawsIntoTheCallersLayout(testCase)
            fig = figure(Visible="off");
            layout = tiledlayout(fig, 1, 2);
            ax = nexttile(layout);
            model = fit(patworks.classification.PLSDA(NumComponents=2), testCase.ClassX, testCase.ClassLabels);
            h = patworks.plot.confusion(model, testCase.Classes, Parent=ax);
            testCase.verifyEqual(h.Axes, ax);
            testCase.verifyEqual(h.Figure, fig);
            h.close();
            testCase.verifyTrue(isgraphics(fig));
        end
    end
end

function result = screeningResult()
    id = (1:6).';
    rmsec = [0.40; 0.45; 0.30; 0.50; NaN; 0.35];
    rmsecv = [0.55; 0.50; 0.70; 0.65; NaN; 0.80];
    ratio = rmsecv ./ rmsec;
    models = table(id, ceil(id / 2), repmat("recipe", 6, 1), repmat("SNV", 6, 1), ...
        repmat("none", 6, 1), [1; 2; 3; 1; 2; 3], [50; 50; 50; 25; 25; 25], rmsec, rmsecv, ratio, ...
        [true; true; false; false; false; false], [true; true; false; false; false; false], ...
        ["passed"; "passed"; "passed"; "passed"; "failed"; "passed"], ...
        'VariableNames', {'ModelID', 'PipelineID', 'Recipe', 'Family', 'VarSelection', ...
        'NumComponents', 'NumVariables', 'RMSEC', 'RMSECV', 'Ratio', 'IsPareto', 'InSweetSpot', 'Status'});
    result = struct('Models', models, 'BestModelID', 2, 'NumPipelines', 3, ...
        'Thresholds', struct('MaxRatio', 1.25, 'RMSECVLimit', 0.6, 'MinRMSECV', 0.5));
end

function [a, b] = pairedTables()
    stream = RandStream('mt19937ar', 'Seed', 5);
    n = 24;
    observed = linspace(1, 10, n).';
    batch = "B" + string(repelem((1:4).', 6));
    a = table("P" + string(1:n).', batch, observed, observed + 0.4*randn(stream, n, 1), ...
        'VariableNames', {'SampleID', 'Batch', 'Observed', 'Predicted'});
    b = a;
    b.Predicted = observed + 0.25*randn(stream, n, 1);
end

function [primary, secondary, transferred, Xp, Xs] = transferSets(d)
    stream = RandStream('mt19937ar', 'Seed', 8);
    standards = d.rows(1:8);
    Xp = standards.X;
    Xs = 1.04 * Xp + 0.02 + 0.002*randn(stream, size(Xp));
    order = [3 1 2 8 7 6 5 4];
    secondary = patworks.SpectralData(Xs(order, :), Axis=d.Axis, AxisName="Wavelength", ...
        AxisUnits="nm", SampleID=standards.SampleID(order));
    primary = patworks.SpectralData(Xp, Axis=d.Axis, AxisName="Wavelength", AxisUnits="nm", ...
        SampleID=standards.SampleID, Name="standards");
    transferred = patworks.SpectralData(Xp + 0.002*randn(stream, size(Xp)), Axis=d.Axis, ...
        SampleID=standards.SampleID);
end
