classdef PlotApiGroupATest < matlab.unittest.TestCase
    %PlotApiGroupATest - patworks.plot data and latent-variable functions (group A)
    %   preprocessing, correlation, splits, loadings, scree, cvCurve,
    %   coefficients, importance and innerRelation: standard output, labels
    %   with units, and the drawn numbers against independent computation.

    properties
        Data
        Model
    end

    methods (TestClassSetup)
        function setup(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
            stream = RandStream('mt19937ar', 'Seed', 7);
            n = 30; axis = 1000:10:1490;
            concentration = linspace(1, 10, n).' + 0.2*randn(stream, n, 1);
            peak = exp(-((axis - 1250)/40).^2);
            other = exp(-((axis - 1100)/60).^2);
            X = concentration * peak + randn(stream, n, 1) * other + 0.5 ...
                + 0.05*randn(stream, n, numel(axis));
            role = repmat("calibration", n, 1); role(21:end) = "test";
            samples = table("S" + string(1:n).', role, mod((1:n).', 3) + 1, ...
                'VariableNames', {'SampleID', 'Role', 'Batch'});
            testCase.Data = patworks.SpectralData(X, Axis=axis, AxisName="Wavelength", ...
                AxisUnits="nm", Y=concentration, ResponseNames="API", ResponseUnits="mg", ...
                Samples=samples, Name="synthetic");
            pipe = patworks.Pipeline({patworks.preprocessing.MeanCenter(), ...
                patworks.regression.PLS(NumComponents=2)});
            testCase.Model = pipe.fit(testCase.Data.role("calibration"));
        end
    end

    methods (TestMethodSetup)
        function closeFigures(testCase)
            before = findall(groot, 'Type', 'figure');
            testCase.addTeardown(@() delete(setdiff(findall(groot, 'Type', 'figure'), before)));
        end
    end

    methods (Test)
        % ---------------------------------------------------------- preprocessing
        function preprocessingDrawsOneFigurePerStage(testCase)
            cal = testCase.Data.role("calibration");
            pipe = patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.preprocessing.RangeSelector(Start=1000, End=1290), ...
                patworks.preprocessing.MeanCenter(), patworks.regression.PLS(NumComponents=2)});
            pipe = pipe.fit(cal);
            h = patworks.plot.preprocessing(pipe, cal, Visible="off");
            testCase.verifyClass(h, 'patworks.plot.Plot');
            testCase.verifyEqual(numel(h), 4);
            testCase.verifyEqual([h(1).Info.Stage h(2).Info.Stage h(4).Info.Stage], [0 1 3]);
            testCase.verifyEqual(string(h(1).Axes.Title.String), "Raw spectra");
            testCase.verifyEqual(string(h(2).Axes.Title.String), "Preprocessed spectra");
            testCase.verifyTrue(any(contains(string(h(2).Axes.Subtitle.String), "Step 1 of 3: SNV")));
            testCase.verifyTrue(any(contains(string(h(3).Axes.Subtitle.String), "Range")));
            testCase.verifyEqual(height(h(2).Data), cal.NumSamples);
            % After SNV: each spectrum centred and divided by its population SD.
            snv = (cal.X - mean(cal.X, 2)) ./ std(cal.X, 1, 2);
            testCase.verifyEqual(h(2).Graphics.Lines(1).YData, snv(1, :), AbsTol=1e-12);
            % The range selector keeps the first 30 wavelengths, on the real axis.
            testCase.verifyEqual(h(3).Info.AxisRange, [1000 1290]);
            testCase.verifyEqual(string(h(3).Axes.XLabel.String), "Wavelength (nm)");
            centred = snv(:, 1:30) - mean(snv(:, 1:30), 1);
            testCase.verifyEqual(h(4).Graphics.Lines(2).YData, centred(2, :), AbsTol=1e-12);
        end

        function preprocessingStepsAndParent(testCase)
            cal = testCase.Data.role("calibration");
            single = patworks.plot.preprocessing(testCase.Model, cal, Steps=1, Visible="off");
            testCase.verifyEqual(numel(single), 1);
            testCase.verifyEqual(single.Info.StepName, "MC");
            fig = figure(Visible="off");
            ax = axes(fig);
            inLayout = patworks.plot.preprocessing(testCase.Model, cal, Steps=0, Parent=ax);
            testCase.verifyEqual(inLayout.Axes, ax);
            testCase.verifyError(@() patworks.plot.preprocessing(testCase.Model, cal, ...
                Parent=ax), 'patworks:plot:Parent');
            testCase.verifyError(@() patworks.plot.preprocessing(testCase.Model, cal, ...
                Steps=2, Visible="off"), 'patworks:plot:Steps');
        end

        % ------------------------------------------------------------ correlation
        function correlationMatchesPearson(testCase)
            d = testCase.Data;
            h = patworks.plot.correlation(d, Exclude=[1400 1490], Visible="off");
            expected = zeros(d.NumVariables, 1);
            for j = 1:d.NumVariables
                R = corrcoef(d.X(:, j), d.Y);
                expected(j) = R(1, 2);
            end
            testCase.verifyEqual(h.Data.r, expected, AbsTol=1e-12);
            testCase.verifyEqual(h.Data.Axis, d.Axis.');
            testCase.verifyEqual(string(h.Axes.XLabel.String), "Wavelength (nm)");
            testCase.verifyEqual(string(h.Axes.YLabel.String), "Correlation r with API");
            testCase.verifyEqual(numel(h.Graphics.Excluded), 1);
            testCase.verifyEqual(h.Graphics.ZeroLine.Value, 0);
            [~, at] = max(abs(expected));
            testCase.verifyEqual(h.Info.AxisAtMaxAbsR, d.Axis(at));
        end

        function correlationHandlesMissingReferencesAndFlatColumns(testCase)
            d = testCase.Data;
            X = d.X; X(:, 1) = 2;
            y = d.Y; y(1:2) = NaN;
            h = patworks.plot.correlation(X, Axis=d.Axis, Y=y, Visible="off");
            testCase.verifyTrue(isnan(h.Data.r(1)));
            testCase.verifyEqual(h.Info.N, d.NumSamples - 2);
            R = corrcoef(X(3:end, 5), y(3:end));
            testCase.verifyEqual(h.Data.r(5), R(1, 2), AbsTol=1e-12);
        end

        % ----------------------------------------------------------------- splits
        function splitsShowFoldMembership(testCase)
            d = testCase.Data;
            s = patworks.modelSelection.makeSplits(d.NumSamples, NumFolds=5, Seed=1);
            h = patworks.plot.splits(s, d, Visible="off");
            testCase.verifySize(h.Info.RoleCodes, [5 d.NumSamples]);
            expected = zeros(5, d.NumSamples);
            for k = 1:5
                expected(k, s(k).TrainIndices) = 1;
                expected(k, s(k).TestIndices) = 2;
            end
            testCase.verifyEqual(h.Info.RoleCodes, expected);
            testCase.verifyEqual(h.Data.TestCount, ones(d.NumSamples, 1));
            testCase.verifyEqual(h.Data.SampleID, d.SampleID);
            testCase.verifyEqual(string(h.Graphics.Legend.String), ["Training" "Test"]);
            testCase.verifyEqual(h.Info.SplitSummary.TestCount, ...
                arrayfun(@(x) numel(x.TestIndices), s(:)));
            testCase.verifyEqual(string(h.Axes.YLabel.String), "Split");
        end

        function splitsGroupByBatchAndReadResults(testCase)
            d = testCase.Data;
            batch = d.Samples.Batch;
            s = patworks.modelSelection.makeSplits(d.NumSamples, Method="group", ...
                Groups=batch, NumFolds=3);
            h = patworks.plot.splits(s, d, GroupBy="Batch", Visible="off");
            testCase.verifyTrue(issorted(h.Data.Group));
            testCase.verifyEqual(numel(h.Graphics.Separators), 2);
            testCase.verifyEqual(h.Info.SplitSummary.SharedGroups, zeros(3, 1));
            expected = zeros(3, d.NumSamples);
            for k = 1:3
                expected(k, s(k).TrainIndices) = 1;
                expected(k, s(k).TestIndices) = 2;
            end
            testCase.verifyEqual(h.Info.RoleCodes, expected(:, h.Data.RowNumber));
            testCase.verifyTrue(contains(string(h.Axes.XLabel.String), "Batch"));

            cal = d.role("calibration");
            folds = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=4);
            cv = patworks.modelSelection.crossValidate(patworks.regression.PLS(NumComponents=1), ...
                cal.X, cal.Y, Splits=folds, Scoring="rmse", NJobs=1);
            fromResult = patworks.plot.splits(cv, cal, Visible="off");
            testCase.verifyEqual(fromResult.Info.NumSplits, 4);
        end

        % --------------------------------------------------------------- loadings
        function loadingsFollowTheAxisWithExplainedVariance(testCase)
            d = testCase.Data;
            model = patworks.decomposition.PCA(NumComponents=3).fit(d);
            h = patworks.plot.loadings(model, d, Visible="off");
            testCase.verifyEqual(h.Data.Values, model.Components(1:3, :), AbsTol=1e-12);
            testCase.verifyEqual(numel(h.Graphics.Lines), 3);
            testCase.verifyEqual(h.Graphics.Lines(2).XData, d.Axis);
            ratio = 100 * model.ExplainedVarianceRatio;
            testCase.verifyEqual(string(h.Graphics.Legend.String{1}), sprintf("PC1 (%.1f %%)", ratio(1)));
            testCase.verifyEqual(string(h.Axes.XLabel.String), "Wavelength (nm)");
            testCase.verifyEqual(string(h.Axes.Title.String), "Loadings");
            testCase.verifyError(@() patworks.plot.loadings(model, Kind="weights", Visible="off"), ...
                'patworks:plot:NoWeights');
            testCase.verifyError(@() patworks.plot.loadings(model, Components=4, Visible="off"), ...
                'patworks:plot:Components');
        end

        function plsWeightsWithoutDataUseVariableIndex(testCase)
            h = patworks.plot.loadings(testCase.Model, Kind="weights", Components=2, Visible="off");
            pls = testCase.Model.Steps{end};
            testCase.verifyEqual(h.Data.Values, pls.XWeights(:, 2).', AbsTol=1e-12);
            testCase.verifyEqual(h.Info.Axis, 1:50);
            testCase.verifyEqual(string(h.Axes.XLabel.String), "Variable");
            testCase.verifyEqual(string(h.Axes.YLabel.String), "Weight (preprocessed space)");
            testCase.verifyEmpty(h.Graphics.Legend);
        end

        % ------------------------------------------------------------------ scree
        function screeShowsXAndYForPLS(testCase)
            pls = testCase.Model.Steps{end};
            h = patworks.plot.scree(testCase.Model, Visible="off");
            x = 100 * double(pls.ExplainedXVarianceRatio(:)).';
            y = 100 * double(pls.ExplainedYVarianceRatio(:)).';
            testCase.verifyEqual(h.Info.ExplainedX, x, AbsTol=1e-10);
            testCase.verifyEqual(h.Info.CumulativeY, cumsum(y), AbsTol=1e-10);
            testCase.verifyEqual(height(h.Data), 4);
            testCase.verifyEqual(h.Data.Block, ["X"; "X"; "Y"; "Y"]);
            testCase.verifyEqual(numel(h.Graphics.Bars), 2);
            testCase.verifyEqual(numel(h.Graphics.Legend.String), 4);
            testCase.verifyEqual(string(h.Axes.YLabel.String), "Explained variance (%)");
        end

        function screeForPCA(testCase)
            model = patworks.decomposition.PCA(NumComponents=4).fit(testCase.Data);
            h = patworks.plot.scree(model, Visible="off");
            testCase.verifyEqual(height(h.Data), 4);
            testCase.verifyEqual(h.Data.Cumulative, cumsum(100 * model.ExplainedVarianceRatio(:)), ...
                AbsTol=1e-10);
            testCase.verifyEqual(string(h.Axes.XLabel.String), "Principal component (PC)");
        end

        % ---------------------------------------------------------------- cvCurve
        function cvCurveMarksTheChosenComponentCount(testCase)
            cal = testCase.Data.role("calibration");
            s = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=5);
            search = patworks.modelSelection.plsPathSearch( ...
                @(~) patworks.preprocessing.MeanCenter(), struct('ID', 1), 1:4, ...
                cal.X, cal.Y, Splits=s, NJobs=1);
            h = patworks.plot.cvCurve(search, cal, Visible="off");
            testCase.verifyEqual(h.Info.Chosen, search.BestNumComponents);
            testCase.verifyEqual(h.Info.Components, 1:4);
            testCase.verifyEqual(h.Info.RMSECV, search.Results.SelectionScore.', AbsTol=1e-12);
            rmsec = zeros(1, 4);
            for a = 1:4
                model = patworks.Pipeline({patworks.preprocessing.MeanCenter(), ...
                    patworks.regression.PLS(NumComponents=a,Scale=false)}).fit(cal);
                rmsec(a) = sqrt(mean((predict(model, cal) - cal.Y).^2));
            end
            testCase.verifyEqual(h.Info.RMSEC, rmsec, RelTol=1e-9);
            testCase.verifyEqual(string(h.Graphics.Legend.String), ["RMSEC" "RMSECV"]);
            testCase.verifyEqual(string(h.Axes.YLabel.String), "RMSE (mg)");
            testCase.verifyEqual(h.Graphics.ChosenLine.Value, search.BestNumComponents);
            card = string(h.Graphics.Metrics.String);
            testCase.verifyTrue(any(contains(card, search.BestNumComponents + " LV")));
            testCase.verifyEqual(height(h.Data), 8);
        end

        function cvCurveWithoutDataShowsOnlyCrossValidation(testCase)
            cal = testCase.Data.role("calibration");
            s = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=4);
            search = patworks.modelSelection.plsPathSearch(@(~) [], struct('ID', 1), 1:3, ...
                cal.X, cal.Y, Splits=s, NJobs=1);
            h = patworks.plot.cvCurve(search, Visible="off");
            testCase.verifyTrue(all(isnan(h.Info.RMSEC)));
            testCase.verifyEmpty(h.Graphics.Legend);
            testCase.verifyEqual(height(h.Data), 3);
            testCase.verifyError(@() patworks.plot.cvCurve(struct('x', 1), Visible="off"), ...
                'patworks:plot:Search');
        end

        % ----------------------------------------------------------- coefficients
        function coefficientsAreInThePreprocessedSpace(testCase)
            d = testCase.Data;
            h = patworks.plot.coefficients(testCase.Model, d, Visible="off");
            pls = testCase.Model.Steps{end};
            testCase.verifyEqual(h.Data.Coefficient, double(pls.Coef(1, :)).', AbsTol=1e-12);
            testCase.verifyEqual(h.Data.Axis, d.Axis.');
            testCase.verifyEqual(string(h.Axes.XLabel.String), "Wavelength (nm)");
            testCase.verifyTrue(contains(string(h.Axes.YLabel.String), "preprocessed space"));
            testCase.verifyTrue(contains(string(h.Axes.YLabel.String), "API"));
            testCase.verifyEqual(h.Graphics.ZeroLine.Value, 0);
            bare = patworks.regression.PLS(NumComponents=2).fit(d.role("calibration"));
            plain = patworks.plot.coefficients(bare, d, Visible="off");
            testCase.verifyFalse(contains(string(plain.Axes.YLabel.String), "preprocessed"));
            testCase.verifyError(@() patworks.plot.coefficients(bare, Response=2, Visible="off"), ...
                'patworks:plot:Response');
        end

        % ------------------------------------------------------------- importance
        function vipMatchesTheTextbookFormula(testCase)
            d = testCase.Data;
            h = patworks.plot.importance(testCase.Model, d, Visible="off");
            pls = testCase.Model.Steps{end};
            W = double(pls.XWeights); T = double(pls.XScores); Q = double(pls.YLoadings);
            ss = sum(T.^2, 1) .* sum(Q.^2, 1);
            p = size(W, 1);
            vip = sqrt(p * sum((W ./ vecnorm(W)).^2 .* ss, 2) / sum(ss));
            testCase.verifyEqual(h.Data.Value, vip, RelTol=1e-10);
            testCase.verifyEqual(sum(h.Data.Value.^2), p, RelTol=1e-10);
            testCase.verifyEqual(h.Info.NumAbove, nnz(vip > 1));
            coral = patworks.plotting.internal.colorRgb(patworks.plotting.Style.ThresholdColor);
            testCase.verifyEqual(h.Graphics.Threshold.Value, 1);
            testCase.verifyEqual(h.Graphics.Threshold.Color, coral, AbsTol=1e-12);
            testCase.verifyEqual(string(h.Graphics.Threshold.LineStyle), "--");
            testCase.verifyEqual(string(h.Axes.XLabel.String), "Wavelength (nm)");
        end

        function selectivityRatioNeedsTheCalibrationData(testCase)
            cal = testCase.Data.role("calibration");
            h = patworks.plot.importance(testCase.Model, cal, Method="sr", Visible="off");
            pls = testCase.Model.Steps{end};
            Xp = cal.X - mean(cal.X, 1);                    % the fitted MeanCenter
            b = double(pls.Coef(1, :)).';
            t = Xp * b / norm(b);
            Xtp = t * (Xp.' * t / (t.' * t)).';
            sr = sum(Xtp.^2, 1) ./ sum((Xp - Xtp).^2, 1);
            testCase.verifyEqual(h.Data.Value, sr.', RelTol=1e-6);
            testCase.verifyEmpty(h.Graphics.Threshold);
            testCase.verifyError(@() patworks.plot.importance(testCase.Model, Method="sr", ...
                Visible="off"), 'patworks:plot:NeedsData');
        end

        % ---------------------------------------------------------- innerRelation
        function innerRelationUsesDeflatedResponseScores(testCase)
            cal = testCase.Data.role("calibration");
            h = patworks.plot.innerRelation(testCase.Model, cal, Visible="off");
            pls = testCase.Model.Steps{end};
            T = transform(testCase.Model, cal);
            ys = (cal.Y - pls.YMean) ./ pls.YStd;
            u = ys / pls.YLoadings(1, 1);
            testCase.verifyEqual(h.Data.XScore, T(:, 1), AbsTol=1e-10);
            testCase.verifyEqual(h.Data.YScore, u, AbsTol=1e-10);
            line = polyfit(T(:, 1), u, 1);
            testCase.verifyEqual(h.Info.Slope, line(1), RelTol=1e-8);
            testCase.verifyEqual(h.Info.Intercept, line(2), AbsTol=1e-8);
            testCase.verifyEqual(string(h.Axes.XLabel.String), "t1 (X score, LV1)");
            testCase.verifyTrue(any(contains(string(h.Graphics.Metrics.String), "Slope")));

            second = patworks.plot.innerRelation(testCase.Model, cal, Component=2, Visible="off");
            u2 = (ys - T(:, 1) * pls.YLoadings(1, 1)) / pls.YLoadings(1, 2);
            testCase.verifyEqual(second.Data.YScore, u2, AbsTol=1e-10);
        end

        function innerRelationSkipsMissingReferences(testCase)
            cal = testCase.Data.role("calibration");
            Y = cal.Y; Y(1:3) = NaN;
            partial = patworks.SpectralData(cal.X, Axis=cal.Axis, Y=Y, Samples=cal.Samples);
            h = patworks.plot.innerRelation(testCase.Model, partial, ColorBy="Batch", Visible="off");
            testCase.verifyEqual(height(h.Data), 17);
            testCase.verifyEqual(h.Data.SampleID, string(cal.SampleID(4:end)));
            testCase.verifyEqual(h.Data.RowNumber, (4:20).');
            testCase.verifyEqual(numel(h.Graphics.Legend.String), 3);
        end
    end
end
