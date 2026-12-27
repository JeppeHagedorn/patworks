classdef PlotApiPipelineTest < matlab.unittest.TestCase
    %PlotApiPipelineTest - How a model was built: pipeline, searchPath and Pipeline.summary
    %   One box per stage with the shared step names, widths against
    %   transformThrough, thumbnails, nested pipelines, Parent mode, the
    %   search path of a screenPLS-shaped result and of real grid and
    %   component-path searches, and the summary table.

    properties
        Data
        Model
    end

    methods (TestClassSetup)
        function setup(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
            stream = RandStream('mt19937ar', 'Seed', 11);
            n = 30; wavelengths = 1000:10:1490;
            concentration = linspace(1, 10, n).' + 0.2*randn(stream, n, 1);
            peak = exp(-((wavelengths - 1250)/40).^2);
            other = exp(-((wavelengths - 1100)/60).^2);
            X = concentration * peak + randn(stream, n, 1) * other + 0.5 ...
                + 0.05*randn(stream, n, numel(wavelengths));
            role = repmat("calibration", n, 1); role(21:end) = "test";
            samples = table("S" + string(1:n).', role, 'VariableNames', {'SampleID', 'Role'});
            testCase.Data = patworks.SpectralData(X, Axis=wavelengths, AxisName="Wavelength", ...
                AxisUnits="nm", Y=concentration, ResponseNames="API", ResponseUnits="mg", ...
                Samples=samples, Name="synthetic");
            cal = testCase.Data.role("calibration");
            pipe = patworks.Pipeline({ ...
                patworks.preprocessing.SavGol(Window=7, PolyOrder=2, Derivative=1), ...
                patworks.preprocessing.SNV(), ...
                patworks.preprocessing.RangeSelector(Start=1100, End=1390, Axis=wavelengths), ...
                patworks.preprocessing.MeanCenter(), ...
                patworks.regression.PLS(NumComponents=2)});
            testCase.Model = pipe.fit(cal);
        end
    end

    methods (TestMethodSetup)
        function closeFigures(testCase)
            before = findall(groot, 'Type', 'figure');
            testCase.addTeardown(@() delete(setdiff(findall(groot, 'Type', 'figure'), before)));
        end
    end

    methods (Test)
        % ---------------------------------------------------------------- pipeline
        function pipelineDrawsOneBoxPerStage(testCase)
            cal = testCase.Data.role("calibration");
            model = testCase.Model;
            h = patworks.plot.pipeline(model, cal, Visible="off");
            testCase.verifyClass(h, 'patworks.plot.Plot');
            testCase.verifyEqual(numel(h.Graphics.Boxes), numel(model.Steps) + 1);
            testCase.verifyEqual(height(h.Data), 6);
            testCase.verifyEqual(h.Data.Stage, (0:5).');
            testCase.verifyEqual(h.Info.NumSteps, 5);
            testCase.verifyEqual(h.Info.Orientation, "horizontal");
            testCase.verifyEqual(h.Data.Kind, ["data"; "transform"; "transform"; "selector"; ...
                "transform"; "model"]);
            % Names are the shared detailed step names.
            for k = 1:numel(model.Steps)
                expected = patworks.plot.internal.stepName(model.Steps{k}, Detail=true, ...
                    Axis=cal.Axis, Units="nm");
                testCase.verifyEqual(h.Data.Name(k + 1), expected);
                testCase.verifyEqual(string(h.Graphics.Names(k + 1).String), expected);
            end
            testCase.verifyEqual(h.Data.Name(1), "synthetic");
            testCase.verifyEqual(h.Data.Name(2), "SG 7 · d1 · poly 2");
            testCase.verifyEqual(h.Data.Name(3), "SNV");
            testCase.verifyEqual(h.Data.Name(4), "Range 1100" + char(8211) + "1390 nm");
            testCase.verifyEqual(h.Data.Name(5), "MC");
            testCase.verifyEqual(h.Data.Name(6), "PLS · 2 LV");
            % Widths against transformThrough on the same data.
            testCase.verifyEqual(h.Data.WidthIn(1), 50);
            testCase.verifyEqual(h.Data.WidthOut(1), 50);
            for k = 1:4
                before = model.transformThrough(cal, k - 1);
                after = model.transformThrough(cal, k);
                testCase.verifyEqual(h.Data.WidthIn(k + 1), size(before, 2));
                testCase.verifyEqual(h.Data.WidthOut(k + 1), size(after, 2));
            end
            testCase.verifyEqual(h.Data.WidthIn(6), 30);
            testCase.verifyEqual(h.Data.WidthOut(6), 2);
            testCase.verifyEqual([h.Data.AxisLow(4) h.Data.AxisHigh(4)], [1100 1390]);
            testCase.verifyEqual([h.Data.AxisLow(1) h.Data.AxisHigh(1)], [1000 1490]);
            % Arrows carry the width change.
            labels = strtrim(string(h.Graphics.ArrowLabels(4).String));
            testCase.verifyEqual(labels(1), "50 " + char(8594) + " 30");
            first = strtrim(string(h.Graphics.ArrowLabels(1).String));
            testCase.verifyEqual(first(:), ["50"; "variables"]);
            testCase.verifyEqual(numel(h.Graphics.ArrowLabels), 5);
            % The selector box shows the kept fraction (30 of 50).
            testCase.verifyEqual(numel(h.Graphics.KeptBars), 2);
            whole = h.Graphics.KeptBars(1).Position(3);
            kept = h.Graphics.KeptBars(2).Position(3);
            testCase.verifyEqual(kept / whole, 30 / 50, AbsTol=1e-12);
            testCase.verifyTrue(contains(h.Data.Parameters(4), "kept 30 of 50"));
            testCase.verifyTrue(contains(h.Data.Parameters(5), "mean spectrum"));
            % The model box gives the explained variance; the card RMSEC.
            testCase.verifyTrue(startsWith(h.Data.Parameters(6), "X "));
            reference = cal.Y;
            rmsec = sqrt(mean((predict(model, cal) - reference).^2));
            testCase.verifyEqual(h.Info.Metrics.RMSEC, rmsec, AbsTol=1e-10);
            testCase.verifyEqual(h.Info.Metrics.Name, "RMSEC");
            testCase.verifyTrue(isnan(h.Info.Metrics.RMSECV));
            card = string(h.Graphics.Metrics.String);
            testCase.verifyTrue(startsWith(card(1), "RMSEC "));
            testCase.verifyTrue(contains(card(1), "mg"));
            testCase.verifyEqual(string(h.Axes.Title.String), "How the model was built");
            testCase.verifyTrue(any(contains(string(h.Axes.Subtitle.String), "synthetic")));
        end

        function pipelineThumbnailsFollowTheStages(testCase)
            cal = testCase.Data.role("calibration");
            h = patworks.plot.pipeline(testCase.Model, cal, Visible="off");
            % Data + four preprocessing stages; the model box has none.
            testCase.verifyEqual(numel(h.Graphics.Thumbnails), 5);
            testCase.verifyEqual(h.Info.NumThumbnails, 5);
            testCase.verifyTrue(all(isgraphics(h.Graphics.Thumbnails, 'axes')));
            % 20 calibration spectra (below MaxSpectra) plus the mean.
            raw = findobj(h.Graphics.Thumbnails(1), 'Type', 'line');
            testCase.verifyEqual(numel(raw), 21);
            meanLine = findobj(h.Graphics.Thumbnails(1), 'Type', 'line', 'LineWidth', 1.3);
            testCase.verifyEqual(meanLine.YData, mean(cal.X, 1), AbsTol=1e-12);
            after = findobj(h.Graphics.Thumbnails(4), 'Type', 'line', 'LineWidth', 1.3);
            testCase.verifyEqual(after.XData, 1100:10:1390);
            % The kept region is shaded on the stage before the selector.
            testCase.verifyEqual(numel(h.Graphics.Regions), 1);
            testCase.verifyTrue(h.Graphics.Regions(1).Parent == h.Graphics.Thumbnails(3));
            testCase.verifyEqual(h.Graphics.Regions(1).XData(:, 1), [1095; 1395; 1395; 1095], ...
                AbsTol=1e-12);
            % Fewer spectra and the mean only.
            few = patworks.plot.pipeline(testCase.Model, cal, MaxSpectra=5, Visible="off");
            testCase.verifyEqual(numel(findobj(few.Graphics.Thumbnails(2), 'Type', 'line')), 6);
            means = patworks.plot.pipeline(testCase.Model, cal, Summary="mean", Visible="off");
            testCase.verifyEqual(numel(findobj(means.Graphics.Thumbnails(2), 'Type', 'line')), 1);
            % Colour by the first response: viridis, lowest API darkest.
            coloured = patworks.plot.pipeline(testCase.Model, cal, ColorBy="response", Visible="off");
            colouredLines = findobj(coloured.Graphics.Thumbnails(1), 'Type', 'line', 'LineWidth', 0.6);
            testCase.verifyEqual(numel(colouredLines), 20);
            testCase.verifyTrue(any(contains(string(coloured.Axes.Subtitle.String), "API")));
            % Without thumbnails there is only the main axes.
            plain = patworks.plot.pipeline(testCase.Model, cal, Thumbnails=false, Visible="off");
            testCase.verifyEmpty(plain.Graphics.Thumbnails);
            testCase.verifyEqual(numel(findall(plain.Figure, 'Type', 'axes')), 1);
        end

        function pipelineCrossValidatedCard(testCase)
            cal = testCase.Data.role("calibration");
            oof = cal.Y + 0.1;
            h = patworks.plot.pipeline(testCase.Model, cal, Predictions=oof, Visible="off");
            testCase.verifyEqual(h.Info.Metrics.RMSECV, 0.1, AbsTol=1e-12);
            card = string(h.Graphics.Metrics.String);
            testCase.verifyTrue(any(startsWith(card, "RMSECV 0.1 mg")));
            fromStruct = patworks.plot.pipeline(testCase.Model, cal, ...
                Predictions=struct('OutOfFoldPredictions', oof), Visible="off");
            testCase.verifyEqual(fromStruct.Info.Metrics.RMSECV, 0.1, AbsTol=1e-12);
            testCase.verifyError(@() patworks.plot.pipeline(testCase.Model, cal, ...
                Predictions=oof(1:5), Visible="off"), 'patworks:plot:Predictions');
            % A test set is labelled RMSEP.
            onTest = patworks.plot.pipeline(testCase.Model, testCase.Data.role("test"), Visible="off");
            testCase.verifyEqual(onTest.Info.Metrics.Name, "RMSEP");
        end

        function pipelineAndCoefficientsTakeTheResponseByName(testCase)
            cal = testCase.Data.role("calibration");
            byIndex = patworks.plot.pipeline(testCase.Model, cal, Response=1, Visible="off");
            byName = patworks.plot.pipeline(testCase.Model, cal, Response="api", Visible="off");
            testCase.verifyEqual(byName.Info.Metrics, byIndex.Info.Metrics);
            testCase.verifyError(@() patworks.plot.pipeline(testCase.Model, cal, ...
                Response="Moisture", Visible="off"), 'patworks:plot:Response');
            coefficientsByIndex = patworks.plot.coefficients(testCase.Model, cal, Visible="off");
            coefficientsByName = patworks.plot.coefficients(testCase.Model, cal, ...
                Response="API", Visible="off");
            testCase.verifyEqual(coefficientsByName.Data, coefficientsByIndex.Data);
            testCase.verifyEqual(coefficientsByName.Info.Response, 1);
            testCase.verifyError(@() patworks.plot.coefficients(testCase.Model, cal, ...
                Response="Moisture", Visible="off"), 'patworks:plot:Response');
        end

        function pipelineNestedStepsAreInline(testCase)
            cal = testCase.Data.role("calibration");
            inner = patworks.Pipeline({patworks.preprocessing.SNV(), patworks.preprocessing.MeanCenter()});
            model = fit(patworks.Pipeline({patworks.preprocessing.SavGol(Window=7, PolyOrder=2), ...
                inner, patworks.regression.PLS(NumComponents=2)}), cal);
            h = patworks.plot.pipeline(model, cal, Visible="off");
            testCase.verifyEqual(numel(h.Graphics.Boxes), 5);   % data, SG, SNV, MC, PLS
            testCase.verifyEqual(h.Info.NumSteps, 4);
            testCase.verifyEqual(h.Data.Name(3:4), ["SNV"; "MC"]);
            testCase.verifyEqual(h.Data.Group, ["" ; ""; "SNV + MC"; "SNV + MC"; ""]);
            testCase.verifyEqual(h.Info.NumGroups, 1);
            testCase.verifyEqual(numel(h.Graphics.Groups), 1);
            testCase.verifyEqual(string(h.Graphics.GroupLabels(1).String), "SNV + MC");
            testCase.verifyEqual(numel(h.Graphics.Thumbnails), 4);
            testCase.verifyEqual(h.Data.WidthOut(1:4), repmat(50, 4, 1));
        end

        function pipelineBareEstimatorParentAndNoData(testCase)
            cal = testCase.Data.role("calibration");
            pls = fit(patworks.regression.PLS(NumComponents=3), cal);
            bare = patworks.plot.pipeline(pls, cal, Visible="off");
            testCase.verifyEqual(numel(bare.Graphics.Boxes), 2);
            testCase.verifyEqual(bare.Data.Name(2), "PLS · 3 LV");
            testCase.verifyEqual(numel(bare.Graphics.Thumbnails), 1);
            testCase.verifyTrue(isfinite(bare.Info.Metrics.RMSEC));

            f = figure(Visible="off");
            ax = axes(f);
            h = patworks.plot.pipeline(testCase.Model, cal, Parent=ax);
            testCase.verifyTrue(h.Axes == ax);
            testCase.verifyEmpty(h.Graphics.Thumbnails);
            testCase.verifyEqual(numel(findall(f, 'Type', 'axes')), 1);
            testCase.verifyEqual(numel(h.Graphics.Boxes), 6);

            boxesOnly = patworks.plot.pipeline(testCase.Model, Visible="off");
            testCase.verifyEqual(boxesOnly.Data.Name(1), "Input");
            testCase.verifyEqual(boxesOnly.Data.WidthOut, [50; 50; 50; 30; 30; 2]);
            testCase.verifyEmpty(boxesOnly.Graphics.Thumbnails);
            testCase.verifyEmpty(boxesOnly.Graphics.Metrics);

            vertical = patworks.plot.pipeline(testCase.Model, cal, Orientation="vertical", Visible="off");
            testCase.verifyEqual(vertical.Info.Orientation, "vertical");
            testCase.verifyLessThan(vertical.Graphics.Boxes(2).Position(2), ...
                vertical.Graphics.Boxes(1).Position(2));

            unfitted = patworks.Pipeline({patworks.preprocessing.SNV(), patworks.regression.PLS()});
            testCase.verifyError(@() patworks.plot.pipeline(unfitted, cal, Visible="off"), ...
                'patworks:plot:NotFitted');
        end

        function pipelineSelectorAndClassifier(testCase)
            cal = testCase.Data.role("calibration");
            labels = repmat("low", cal.NumSamples, 1);
            labels(cal.Y > median(cal.Y)) = "high";
            model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.preprocessing.IndexSelector(Features=[1:10, 30:40]), ...
                patworks.classification.PLSDA(NumComponents=2)}), cal.X, labels);
            h = patworks.plot.pipeline(model, cal, Visible="off");
            testCase.verifyEqual(h.Data.Kind, ["data"; "transform"; "selector"; "model"]);
            testCase.verifyEqual(h.Data.Name(3), "Select 21 var · 2 regions");
            testCase.verifyEqual(h.Data.Name(4), "PLSDA · 2 LV");
            testCase.verifyTrue(contains(h.Data.Parameters(3), "kept 21 of 50 (42 %)"));
            testCase.verifyTrue(contains(h.Data.Parameters(4), "2 classes"));
            testCase.verifyTrue(isnan(h.Info.Metrics.RMSEC));   % no RMSE for a classifier
            testCase.verifyEmpty(h.Graphics.Metrics);
            testCase.verifyEqual(h.Data.WidthOut(3), 21);
        end

        % ----------------------------------------------------------------- summary
        function summaryListsStepsWidthsAndLearned(testCase)
            cal = testCase.Data.role("calibration");
            model = testCase.Model;
            T = summary(model);
            testCase.verifyEqual(height(T), 5);
            testCase.verifyEqual(T.Properties.VariableNames, {'Step', 'Name', 'Class', 'Settings', ...
                'WidthIn', 'WidthOut', 'Learned', 'Group'});
            for k = 1:5
                testCase.verifyEqual(T.Name(k), patworks.plot.internal.stepName(model.Steps{k}, Detail=true));
                testCase.verifyEqual(T.Class(k), string(class(model.Steps{k})));
            end
            for k = 1:4
                testCase.verifyEqual(T.WidthOut(k), size(model.transformThrough(cal, k), 2));
            end
            testCase.verifyEqual(T.WidthIn, [50; 50; 50; 30; 30]);
            testCase.verifyEqual(T.WidthOut(5), 2);
            testCase.verifyEqual(T.Learned(2), "nothing (row-wise)");
            testCase.verifyTrue(startsWith(T.Learned(3), "kept 30 of 50"));
            testCase.verifyEqual(T.Learned(4), "mean spectrum");
            testCase.verifyEqual(T.Learned(5), "2 LV");
            testCase.verifyTrue(contains(T.Settings(1), "Window 7"));
            testCase.verifyTrue(contains(T.Settings(1), "Derivative 1"));
            testCase.verifyEqual(T.Settings(2), "");
            testCase.verifyTrue(contains(T.Settings(3), "Start 1100"));
            testCase.verifyTrue(all(T.Group == ""));

            printed = evalc('summary(model)');
            testCase.verifyTrue(contains(printed, "SG 7 · d1 · poly 2"));
            testCase.verifyTrue(contains(printed, "Pipeline with 5 steps"));

            unfitted = summary(patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.regression.PLS(NumComponents=4)}));
            testCase.verifyEqual(unfitted.Learned, ["not fitted"; "not fitted"]);
            testCase.verifyTrue(all(isnan(unfitted.WidthIn)));
            testCase.verifyEqual(unfitted.Name(2), "PLS · 4 LV");

            bare = summary(patworks.Pipeline.fromFittedSteps({model.Steps{end}}));
            testCase.verifyEqual(height(bare), 1);
            testCase.verifyEqual(bare.Learned, "2 LV");
        end

        % -------------------------------------------------------------- searchPath
        function searchPathOnAScreeningResult(testCase)
            result = screenStub();
            h = patworks.plot.searchPath(result, TopK=3, Units="mg", Visible="off");
            testCase.verifyClass(h, 'patworks.plot.Plot');
            testCase.verifyEqual(h.Info.NumStages, 3);
            testCase.verifyEqual(h.Info.StageNames, ["Stage 1", "Stage 2", "Latent variables"]);
            testCase.verifyEqual(height(h.Data), 6);
            testCase.verifyEqual(h.Data.Option, ["none"; "SNV"; "MC"; "Autoscale"; "1 LV"; "2 LV"]);
            % Best RMSECV per option over the passed models (model 8 failed).
            rmsecv = result.Models.RMSECV;
            choices = [result.ChoiceMatrix(result.Models.PipelineID, :), result.Models.NumComponents];
            for r = 1:height(h.Data)
                users = choices(:, h.Data.Stage(r)) == h.Data.OptionIndex(r);
                testCase.verifyEqual(h.Data.BestScore(r), min(rmsecv(users), [], 'omitnan'), AbsTol=1e-12);
                testCase.verifyEqual(h.Data.NumModels(r), nnz(users));
            end
            % The chosen model (6: SNV, MC, 2 LV) is the thick path.
            testCase.verifyEqual(h.Info.ChosenPath, [2 1 2]);
            testCase.verifyEqual(h.Data.OnChosenPath, logical([0; 1; 1; 0; 0; 1]));
            testCase.verifyEqual(h.Info.ChosenScore, 0.30, AbsTol=1e-12);
            testCase.verifyEqual(h.Graphics.Chosen.XData(:).', [1 2 3]);
            testCase.verifyEqual(h.Graphics.Chosen.LineWidth, 3.2);
            testCase.verifyEqual(h.Info.NumPaths, 3);
            testCase.verifyTrue(contains(string(h.Graphics.Colorbar.Label.String), "RMSECV (mg)"));
            % The lines to the next stage start at the right of a node: its
            % name stands above it, and below the stage name.
            for r = 1:height(h.Data)
                label = h.Graphics.Labels(r);
                if h.Data.Stage(r) < 3
                    testCase.verifyEqual(string(label.HorizontalAlignment), "center");
                    testCase.verifyEqual(label.Position(1), h.Data.Stage(r), AbsTol=1e-12);
                    testCase.verifyEqual(string(label.VerticalAlignment), "bottom");
                else
                    testCase.verifyEqual(string(label.HorizontalAlignment), "left");
                    testCase.verifyEqual(string(label.VerticalAlignment), "middle");
                end
                % No Extent here: a display without fonts gives every text
                % the same placeholder size.
                testCase.verifyLessThan(label.Position(2), h.Graphics.Headers(1).Position(2) - 0.05);
            end
            % Another model can be traced.
            other = patworks.plot.searchPath(result, Chosen=1, TopK=0, Visible="off");
            testCase.verifyEqual(other.Info.ChosenPath, [1 1 1]);
            testCase.verifyEmpty(other.Graphics.Others);
            testCase.verifyError(@() patworks.plot.searchPath(result, Chosen=99, Visible="off"), ...
                'patworks:plot:Chosen');
            testCase.verifyError(@() patworks.plot.searchPath(struct('x', 1), Visible="off"), ...
                'patworks:plot:SearchResult');
        end

        function searchPathCollapsesLongColumns(testCase)
            windows = {5, 7, 9, 11, 13};
            steps = cellfun(@(w) patworks.preprocessing.SavGol(Window=w, PolyOrder=2), windows, ...
                'UniformOutput', false);
            models = table((1:5).', (1:5).', ones(5, 1), [0.5; 0.4; 0.3; 0.35; 0.6], ...
                repmat("passed", 5, 1), ...
                'VariableNames', {'ModelID', 'PipelineID', 'NumComponents', 'RMSECV', 'Status'});
            result = struct('Models', models, 'BestModelID', 4, 'StageCells', {{steps}}, ...
                'ChoiceMatrix', (1:5).');
            h = patworks.plot.searchPath(result, MaxNodes=3, Visible="off");
            stage1 = h.Data(h.Data.Stage == 1, :);
            testCase.verifyEqual(height(stage1), 3);
            testCase.verifyEqual(stage1.OptionIndex(1:2), [3; 4]);
            testCase.verifyEqual(stage1.Option(3), "+3 more");
            testCase.verifyEqual(stage1.Collapsed, [0; 0; 3]);
            testCase.verifyEqual(stage1.BestScore(3), 0.4, AbsTol=1e-12);
            testCase.verifyEqual(stage1.NumModels(3), 3);
            % The chosen option is always shown, even when it is not among the best.
            worst = patworks.plot.searchPath(result, Chosen=5, MaxNodes=3, Visible="off");
            shown = worst.Data.OptionIndex(worst.Data.Stage == 1);
            testCase.verifyEqual(shown(1:2), [3; 5]);
            testCase.verifyTrue(worst.Data.OnChosenPath(2));
        end

        function searchPathOnAGridSearch(testCase)
            cal = testCase.Data.role("calibration");
            splits = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=4);
            settingsGrid = patworks.modelSelection.parameterGrid(struct('Name', ["MC" "SNV"], ...
                'NumComponents', 1:3));
            factory = @(p) patworks.Pipeline({prefix(p), patworks.regression.PLS(NumComponents=p.NumComponents)});
            result = patworks.modelSelection.gridSearch(factory, settingsGrid, cal.X, cal.Y, ...
                Splits=splits, NJobs=1);
            h = patworks.plot.searchPath(result, Visible="off");
            testCase.verifyEqual(h.Info.StageNames, ["Name", "Latent variables"]);
            testCase.verifyEqual(h.Info.ChosenRow, result.BestIndex);
            chosen = h.Data(h.Data.OnChosenPath, :);
            testCase.verifyEqual(height(chosen), 2);
            testCase.verifyEqual(chosen.Option(1), string(result.BestParameters.Name));
            testCase.verifyEqual(chosen.Option(2), result.BestParameters.NumComponents + " LV");
            testCase.verifyEqual(h.Info.ChosenScore, result.BestScore, AbsTol=1e-12);
            scores = result.Results.SelectionScore;
            counts = cellfun(@(p) p.NumComponents, result.Results.Parameters);
            lvRows = h.Data(h.Data.Stage == 2, :);
            for r = 1:height(lvRows)
                testCase.verifyEqual(lvRows.BestScore(r), min(scores(counts == lvRows.OptionIndex(r))), ...
                    AbsTol=1e-12);
            end
        end

        function searchPathOnAComponentPathSearch(testCase)
            cal = testCase.Data.role("calibration");
            splits = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=4);
            search = patworks.modelSelection.plsPathSearch(@prefix, struct('Name', {"MC", "SNV"}), ...
                1:4, cal.X, cal.Y, Splits=splits, NJobs=1);
            h = patworks.plot.searchPath(search, Units="mg", Visible="off");
            testCase.verifyEqual(h.Info.StageNames, ["Preprocessing", "Latent variables"]);
            testCase.verifyEqual(h.Data.Option(h.Data.Stage == 1), ["MC"; "SNV"]);
            testCase.verifyEqual(h.Info.ChosenPath, [search.BestPreprocessingIndex, search.BestNumComponents]);
            testCase.verifyEqual(h.Info.ChosenScore, search.BestScore, AbsTol=1e-12);
            testCase.verifyEqual(h.Data.NumModels(h.Data.Stage == 2), repmat(2, 4, 1));
        end
    end
end

function step = prefix(p)
    % Preprocessing recipe of a candidate by name.
    if p.Name == "MC"
        step = patworks.preprocessing.MeanCenter();
    else
        step = patworks.Pipeline({patworks.preprocessing.SNV(), patworks.preprocessing.MeanCenter()});
    end
end

function result = screenStub()
    % A screenPLS-shaped result: 2 stages x 2 options x 2 LV counts = 8 models.
    stageCells = {{[], patworks.preprocessing.SNV()}, ...
        {patworks.preprocessing.MeanCenter(), patworks.preprocessing.StandardScaler()}};
    choiceMatrix = [1 1; 1 2; 2 1; 2 2];
    id = (1:8).';
    rmsecv = [0.60; 0.50; 0.55; 0.45; 0.40; 0.30; 0.42; NaN];
    status = repmat("passed", 8, 1);
    status(8) = "failed";
    models = table(id, ceil(id / 2), repmat([1; 2], 4, 1), rmsecv, status, ...
        'VariableNames', {'ModelID', 'PipelineID', 'NumComponents', 'RMSECV', 'Status'});
    result = struct('Models', models, 'BestModelID', 6, 'StageCells', {stageCells}, ...
        'ChoiceMatrix', choiceMatrix);
end
