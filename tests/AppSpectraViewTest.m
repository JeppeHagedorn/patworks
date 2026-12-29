classdef AppSpectraViewTest < matlab.unittest.TestCase
    %AppSpectraViewTest - The app spectra panel keeps every spectrum visible within a vertex budget
    %   Lines within the budget; above it a density image to which every
    %   spectrum contributes (with the vertical run between neighbouring
    %   points filled), the most atypical spectra as lines, and every line
    %   again on settle. Cohorts, legends, events, data tips, the prompt,
    %   the shared tiled layout and its colour bar. Checked against closed
    %   forms, always in hidden figures.

    properties (Access = private)
        Figure
        Parent
    end

    methods (TestClassSetup)
        function addPaths(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (TestMethodSetup)
        function createParent(testCase)
            fig = uifigure('Visible', 'off', 'Position', [100 100 900 420]);
            testCase.addTeardown(@() delete(fig));
            testCase.Figure = fig;
            testCase.Parent = uigridlayout(fig, [1 1]);
        end
    end

    methods (Test, TestTags = {'Graphics'})
        function withinTheBudgetEverySpectrumIsALine(testCase)
            [X, axisValues] = exampleSpectra(12, 61);
            v = testCase.view(Title="Raw", YLabel="Absorbance", XLabel="nm", Tag="Raw");
            v.setData(X, axisValues);

            testCase.verifyEqual(v.Mode, "lines");
            testCase.verifyEqual(v.NumVertices, numel(X));
            testCase.verifyEqual(drawnLines(v), reshape(X.', 1, []));
            spectra = findall(v.Axes, 'Tag', 'PATworksSpectra');
            testCase.verifyNumElements(spectra, 1);
            testCase.verifyEqual(spectra.XData(1:numel(axisValues)), axisValues);
            testCase.verifyEqual(string(findall(v.Axes, 'Tag', 'PATworksDensity').Visible), "off");
            % Title (bold) and info line are text the layout does not
            % measure; the axes' own title and subtitle stay blank.
            shown = string(v.TitleLabel.String);
            testCase.verifyEqual(shown(1), "Raw");
            testCase.verifyEqual(v.TitleString, "Raw");
            testCase.verifyEqual(string(v.TitleLabel.Tag), "RawTitle");
            testCase.verifyEqual(string(v.TitleLabel.FontWeight), "bold");
            testCase.verifyEqual(string(v.InfoLabel.String), "12 spectra");
            testCase.verifyEqual(v.InfoString, "12 spectra");
            testCase.verifyEqual(string(v.InfoLabel.Tag), "RawInfo");
            blank = [string(v.Axes.Title.String), string(v.Axes.Subtitle.String)];
            testCase.verifyEqual(blank, [" " " "]);
            v.setTitle("Raw spectra");
            v.setInfo("changed");
            testCase.verifyEqual(v.TitleString, "Raw spectra");
            testCase.verifyEqual(v.InfoString, "changed");
            testCase.verifyEqual([string(v.Axes.Title.String), string(v.Axes.Subtitle.String)], blank, ...
                'New text changes nothing the layout measures.');
            testCase.verifyEqual(string(v.Axes.XLimitMethod), "tight");
            testCase.verifyEqual(string(v.Axes.YLabel.String), "Absorbance");
            testCase.verifyEqual(string(v.Axes.XDir), "normal");
            testCase.verifyEqual(legendText(testCase), "Calibration · 12");
            testCase.verifyEqual(spectra.Color(1:3), validatecolor(patworks.plotting.Style.DatasetColors.train));
            % MATLAB's own axes toolbar (it floats) and default interactions.
            testCase.verifyEqual(string(v.Axes.Toolbar.Visible), "on");
            testCase.verifyTrue(v.Interactive);
        end

        function aboveTheBudgetEverySpectrumIsInTheDensityImage(testCase)
            [X, axisValues] = exampleSpectra(40, 100);
            outlier = 7;
            X(outlier, :) = X(outlier, :) + 10;   % far above the others
            v = testCase.view(LineBudget=1000);
            v.setData(X, axisValues);

            testCase.verifyEqual(v.Mode, "density");
            testCase.verifyLessThanOrEqual(v.NumVertices, v.NumAtypical * size(X, 2));
            counts = v.Density.Counts;
            % Every point lands in the image: each axis bin holds every spectrum.
            testCase.verifyEqual(size(counts, 2), size(X, 2));
            testCase.verifyGreaterThanOrEqual(sum(counts, 1), repmat(size(X, 1), 1, size(X, 2)));
            testCase.verifyEqual(v.Density.YLimits, [min(X, [], 'all'), max(X, [], 'all')]);

            % The isolated spectrum is a faint track of single counts.
            rows = size(counts, 1);
            limits = v.Density.YLimits;
            bins = min(rows, 1 + floor((X(outlier, :) - limits(1)) / diff(limits) * rows));
            track = counts(sub2ind(size(counts), bins, 1:size(X, 2)));
            testCase.verifyEqual(track, ones(1, size(X, 2)));
            image = findall(v.Axes, 'Tag', 'PATworksDensity');
            testCase.verifyEqual(string(image.Visible), "on");
            alpha = image.AlphaData(sub2ind(size(counts), bins, 1:size(X, 2)));
            testCase.verifyEqual(alpha, ones(1, size(X, 2)));
            red = image.CData(:, :, 1);
            testCase.verifyLessThan(red(sub2ind(size(counts), bins, 1:size(X, 2))), 1);

            % ... and the most atypical one is drawn as a line over it.
            testCase.verifyEqual(v.Atypical(1), outlier);
            testCase.verifyNumElements(v.Atypical, v.NumAtypical);
            overlays = findall(v.Axes, 'Tag', 'PATworksAtypical', 'Visible', 'on');
            testCase.verifyNumElements(overlays, v.NumAtypical);
            found = arrayfun(@(h) isequal(h.YData, X(outlier, :)), overlays);
            testCase.verifyEqual(nnz(found), 1);
            testCase.verifyEqual(string(findall(v.Axes, 'Tag', 'PATworksSpectra').Visible), "off");
            testCase.verifySubstring(string(v.InfoLabel.String), "Density of all 40 spectra");
            testCase.verifyEqual(legendText(testCase), ...
                ["All 40 spectra (density)", "20 most atypical (lines)"]);

            % settle draws every spectrum as a line again.
            v.settle();
            testCase.verifyEqual(v.Mode, "lines");
            testCase.verifyEqual(v.NumVertices, numel(X));
            testCase.verifyEqual(drawnLines(v), reshape(X.', 1, []));
            testCase.verifyEqual(string(image.Visible), "off");
            testCase.verifyEmpty(v.Atypical);
            testCase.verifyEqual(legendText(testCase), "Calibration · 40");

            % Back to the cached density image: the atypical lines return.
            v.markEditing();
            testCase.verifyEqual(v.Mode, "density");
            testCase.verifyEqual(v.Atypical(1), outlier);
            testCase.verifyNumElements(v.Atypical, v.NumAtypical);
            testCase.verifyNumElements(findall(v.Axes, 'Tag', 'PATworksAtypical', 'Visible', 'on'), v.NumAtypical);
            testCase.verifyEqual(legendText(testCase), ...
                ["All 40 spectra (density)", "20 most atypical (lines)"]);
        end

        function aLegendIsMadeAnewWhenItsEntriesChange(testCase)
            % Other entries, or another text, in a legend already drawn
            % left its box at the size of the old ones: a new legend then,
            % the same one when nothing in it differs. Always one row above
            % the plot, clickable.
            [X, axisValues] = exampleSpectra(40, 100);
            v = testCase.view(LineBudget=1000);
            v.setData(X, axisValues);
            first = v.Axes.Legend;
            v.setData(X + 1, axisValues);
            testCase.verifySameHandle(v.Axes.Legend, first, 'The same entries: the same legend.');
            v.showAllLines(true);
            testCase.verifyFalse(isvalid(first));
            second = v.Axes.Legend;
            testCase.verifyEqual(legendText(testCase), "Calibration · 40");
            v.markExcluded(3);
            testCase.verifyEqual(legendText(testCase), ["Calibration · 39", "Excluded · 1"]);
            testCase.verifyFalse(isvalid(second));
            third = v.Axes.Legend;
            v.markExcluded([3 4]);   % the same entries, other text
            testCase.verifyEqual(legendText(testCase), ["Calibration · 38", "Excluded · 2"]);
            testCase.verifyFalse(isvalid(third));
            last = v.Axes.Legend;
            testCase.verifyEqual(string(last.Location), "northoutside");
            testCase.verifyEqual(string(last.Orientation), "horizontal");
            testCase.verifyEqual(last.FontSize, ...   % 11 pixels, given in points
                patworks.app.internal.AppTheme.points(patworks.plotting.Style.LegendFontSize), AbsTol=1e-6);
            testCase.verifyFalse(contains(string(func2str(last.ItemHitFcn)), "defaultItemHitCallback"));
        end

        function aNewLegendIsMeasuredAgainOnce(testCase)
            % The height itself is not tested: hidden windows on Linux
            % measure text with a stand-in.
            [X, axisValues] = exampleSpectra(12, 100);
            v = testCase.view(LineBudget=1e6);
            testCase.verifyFalse(v.needsLegendFit(), 'No legend yet.');
            v.setData(X, axisValues);
            v.showAllLines(true);
            drawnow;
            lgd = v.Axes.Legend;
            size_ = lgd.FontSize;
            % The timer's two steps.
            testCase.verifyTrue(v.needsLegendFit());
            v.fitLegend();
            testCase.verifyEqual(lgd.FontSize, size_ + 1, AbsTol=1e-9);
            testCase.verifyTrue(v.needsLegendFit(), 'The text still has to get its size back.');
            v.fitLegend();
            testCase.verifyEqual(lgd.FontSize, size_, AbsTol=1e-9);
            testCase.verifyFalse(v.needsLegendFit());
            v.fitLegend();
            testCase.verifyEqual(lgd.FontSize, size_, AbsTol=1e-9);
            testCase.verifySameHandle(v.Axes.Legend, lgd);

            % What code does after a drawnow, whatever the height.
            for height_ = [1, Inf]
                v.markExcluded(3 + isinf(height_));
                v.markExcluded(zeros(1, 0));
                testCase.verifyTrue(v.needsLegendFit(), 'A new legend is checked anew.');
                drawnow;
                v.checkLegend(height_);
                testCase.verifyFalse(v.needsLegendFit());
                testCase.verifyEqual(v.Axes.Legend.FontSize, size_, AbsTol=1e-9);
            end

            % Between the timer's two steps.
            v.markExcluded(3);
            v.fitLegend();
            v.checkLegend();
            testCase.verifyFalse(v.needsLegendFit());
            testCase.verifyEqual(v.Axes.Legend.FontSize, size_, AbsTol=1e-9);
        end

        function aSpikeAtOneVariableIsRankedAtypical(testCase)
            % 2000 variables are binned in groups of 3 (DensityColumns 600).
            % A spike at one variable that is not the first of its group
            % (1001: groups start at 1, 4, ..., 999, 1000 is not) still
            % ranks the spectrum among the atypical: the ranking uses the
            % group envelopes. The axis runs high to low, so the overlay
            % line is also checked against the spectrum as given.
            [X, axisValues] = exampleSpectra(500, 2000);
            axisValues = flip(axisValues);
            spiked = 123;
            spike = 1001;
            testCase.assumeNotEqual(mod(spike - 1, 3), 0);
            X(spiked, spike) = X(spiked, spike) + 20 * (max(X, [], 'all') - min(X, [], 'all'));
            v = testCase.view(LineBudget=1000);
            v.setData(X, axisValues);

            testCase.verifyEqual(v.Mode, "density");
            testCase.verifyTrue(ismember(spiked, v.Atypical), ...
                "The spectrum with a single-variable spike is among the atypical.");
            testCase.verifyEqual(v.Atypical(1), spiked);
            overlays = findall(v.Axes, 'Tag', 'PATworksAtypical', 'Visible', 'on');
            found = arrayfun(@(h) isequal(h.YData, X(spiked, :)), overlays);
            testCase.verifyEqual(nnz(found), 1, "The overlay line is the spiked spectrum, in axis order.");
        end

        function everyValueLandsInAFilledBin(testCase)
            % Every finite value, and every +Inf (top bin) and -Inf (bottom
            % bin), at (row, variable) lands in a bin of the density image
            % that counts at least one spectrum: on an evenly spaced,
            % descending axis binned in groups (500 x 2000), and on an
            % uneven axis binned one variable at a time. NaN gaps are left
            % out; nothing else is.
            [X, axisValues] = exampleSpectra(500, 2000);
            X(10, 50:60) = NaN;
            X(11, :) = NaN;
            X(20, 100) = Inf;
            X(30, 700) = -Inf;
            X(31, 1999) = Inf;
            steps = 1 + mod(0:numel(axisValues) - 2, 3);   % one step between each pair of variables
            cases = {flip(axisValues), 1100 + [0, cumsum(steps)]};
            for c = 1:numel(cases)
                position = cases{c};
                v = testCase.view(LineBudget=1000);
                v.setData(X, position);
                testCase.assertEqual(v.Mode, "density");
                counts = v.Density.Counts;
                [rows, columns] = size(counts);
                limits = v.Density.YLimits;
                values = X;
                values(values == Inf) = limits(2);
                values(values == -Inf) = limits(1);
                bins = min(rows, 1 + floor((values - limits(1)) / diff(limits) * rows));
                column = imageColumns(position, columns);
                where = ~isnan(values);
                [~, variable] = find(where);
                filled = counts(sub2ind([rows columns], bins(where), reshape(column(variable), [], 1)));
                testCase.verifyTrue(all(filled >= 1), ...
                    sprintf('Axis case %d: %d values fall in empty bins.', c, nnz(filled < 1)));
                delete(v);
            end
        end

        function nanGapsAddNoCounts(testCase)
            % A spectrum that is constant along the axis fills one bin per
            % finite value: 11 spectra (one is all NaN) at 80 variables
            % (20 are a gap) give 880 counts, none in the gap.
            v = testCase.view(LineBudget=1000);
            X = (1:12).' * ones(1, 100);
            X(:, 41:60) = NaN;
            X(5, :) = NaN;
            v.setData(X, 1:100);
            testCase.assertEqual(v.Mode, "density");
            counts = v.Density.Counts;
            testCase.verifyEqual(size(counts, 2), 100);
            testCase.verifyEqual(sum(counts, 'all'), 880);
            testCase.verifyEqual(nnz(counts(:, 41:60)), 0);
            testCase.verifyEqual(sum(counts(:, [1:40, 61:100]), 1), repmat(11, 1, 80));

            % Variables binned in groups, on a descending axis: an image
            % column whose variables are all NaN stays empty, and an
            % all-NaN spectrum changes nothing.
            [X, axisValues] = exampleSpectra(500, 2000);
            axisValues = flip(axisValues);
            gap = false(1, 2000);
            gap(501:700) = true;
            X(:, gap) = NaN;
            v.setData(X, axisValues);
            counts = v.Density.Counts;
            column = imageColumns(axisValues, size(counts, 2));
            empty = setdiff(column(gap), column(~gap));
            testCase.assertGreaterThan(numel(empty), 50);
            testCase.verifyEqual(nnz(counts(:, empty)), 0);
            testCase.verifyGreaterThanOrEqual(sum(counts(:, unique(column(~gap))), 1), 500);
            v.setData([X; nan(1, 2000)], axisValues);
            testCase.verifyEqual(v.Density.Counts, counts);

            % Nothing but NaN: an empty image. One spectrum: one track.
            single = testCase.view(LineBudget=1);
            single.setData(nan(2, 4), 1:4);
            testCase.verifyEqual(nnz(single.Density.Counts), 0);
            single.setData([1 1 NaN 2 2], 1:5);
            testCase.verifyEqual(single.Mode, "density");
            testCase.verifyEqual(sum(single.Density.Counts, 1), [1 1 0 1 1]);
        end

        function spectraWithNaNOrInfAreReportedAndRanked(testCase)
            % An all-NaN spectrum (what SNV makes of a constant one) cannot
            % be drawn, but it is counted in the info line in both modes and
            % ranked first among the atypical, with the one holding Inf.
            [X, axisValues] = exampleSpectra(40, 100);
            X(5, :) = NaN;
            X(9, 30) = Inf;
            v = testCase.view(LineBudget=1000);
            v.setData(X, axisValues);
            testCase.verifyEqual(v.Mode, "density");
            testCase.verifyEqual(sort(v.Atypical(1:2)), [5 9]);
            testCase.verifySubstring(string(v.InfoLabel.String), "2 spectra have NaN/Inf values");
            v.settle();
            testCase.verifyEqual(v.Mode, "lines");
            testCase.verifyEqual(string(v.InfoLabel.String), "40 spectra · 2 spectra have NaN/Inf values");
            X(9, 30) = 1;
            v.setData(X, axisValues);
            v.settle();
            testCase.verifyEqual(string(v.InfoLabel.String), "40 spectra · 1 spectrum has NaN/Inf values");
        end

        function aSteepSpectrumIsAContinuousTrack(testCase)
            % Two spectra: a flat one and one that jumps from bottom to top
            % between two neighbouring points. The column of the jump holds
            % every bin between them, not two dots.
            width = 20;
            X = [zeros(1, width); [zeros(1, 10), ones(1, 10)]];
            v = testCase.view(LineBudget=1, NumAtypical=0);
            v.setData(X, 1:width);
            counts = v.Density.Counts;
            rows = size(counts, 1);
            testCase.verifyEqual(counts(:, 10), [2; ones(rows - 2, 1); 0]);
            % Elsewhere each spectrum fills its own bin only.
            testCase.verifyEqual(counts(:, 5), [2; zeros(rows - 1, 1)]);
            testCase.verifyEqual(counts(:, 15), [1; zeros(rows - 2, 1); 1]);
            testCase.verifyEqual(counts(:, width), [1; zeros(rows - 2, 1); 1]);
        end

        function valueColouredLinesGetAGreyDensityAndKey(testCase)
            [X, axisValues] = exampleSpectra(30, 50);
            v = testCase.view(ColorValues=(1:30).', LineBudget=100);
            v.setData(X, axisValues);
            testCase.verifyEqual(v.Mode, "density");
            T = patworks.app.internal.AppTheme;
            image = findall(v.Axes, 'Tag', 'PATworksDensity');
            filled = v.Density.Counts > 0;
            for channel = 1:3
                plane = image.CData(:, :, channel);
                low = min(T.DensityLight(channel), T.DensityDark(channel));
                high = max(T.DensityLight(channel), T.DensityDark(channel));
                testCase.verifyGreaterThanOrEqual(plane(filled), low - 1e-12);
                testCase.verifyLessThanOrEqual(plane(filled), high + 1e-12);
            end
            testCase.verifyGreaterThanOrEqual(image.AlphaData(filled), 0.3 - 1e-12);
            testCase.verifyEqual(image.AlphaData(~filled), zeros(nnz(~filled), 1));
            v.settle();
            key = findall(v.Axes, 'Tag', 'PATworksCohortKey');
            testCase.verifyEqual(key.Color(1:3), T.Heading, AbsTol=1e-12);
        end

        function viewHasNoTimerOfItsOwn(testCase)
            before = numel(timerfindall);
            [X, axisValues] = exampleSpectra(30, 50);
            v = testCase.view(LineBudget=100);
            v.setData(X, axisValues);
            v.markEditing();
            testCase.verifyEqual(v.Mode, "density");
            testCase.verifyEqual(numel(timerfindall), before);
        end

        function editingAndAllLinesSwitchTheMode(testCase)
            [X, axisValues] = exampleSpectra(30, 50);
            v = testCase.view(LineBudget=100);
            v.setData(X, axisValues);
            v.settle();
            testCase.verifyEqual(v.Mode, "lines");
            v.markEditing();
            testCase.verifyEqual(v.Mode, "density");
            testCase.verifyGreaterThanOrEqual(sum(v.Density.Counts, 'all'), numel(X));

            v.showAllLines(true);
            testCase.verifyTrue(v.AllLines);
            testCase.verifyEqual(v.Mode, "lines");
            v.setData(2 * X, axisValues);
            testCase.verifyEqual(v.Mode, "lines");
            testCase.verifyEqual(drawnLines(v), reshape(2 * X.', 1, []));
            v.markEditing();
            testCase.verifyEqual(v.Mode, "lines");

            v.showAllLines(false);
            v.LineBudget = Inf;
            v.markEditing();
            testCase.verifyEqual(v.Mode, "lines", 'Within the budget there is no density view.');
        end

        function highlightedAndExcludedSpectraAreMarked(testCase)
            [X, axisValues] = exampleSpectra(12, 61);
            v = testCase.view();
            v.setData(X, axisValues);
            v.highlight([3 3]);
            v.markExcluded(5);
            testCase.verifyEqual(v.Highlighted, 3);
            mark = findall(v.Axes, 'Tag', 'PATworksSelectionMark');
            testCase.verifyEqual(mark.YData(1:numel(axisValues)), X(3, :));
            excluded = findall(v.Axes, 'Tag', 'PATworksExcludedMark');
            testCase.verifyEqual(excluded.YData(1:numel(axisValues)), X(5, :));
            testCase.verifyEqual(string(excluded.LineStyle), "--");
            testCase.verifyEqual(legendText(testCase), ["Calibration · 11", "Selected · Spectrum 3", "Excluded · 1"]);
            testCase.verifyEqual(string(v.InfoLabel.String), "11 included · 1 excluded (dashed)");
            % The selection lies on top of the excluded spectra.
            children = allchild(v.Axes);
            testCase.verifyLessThan(find(children == mark), find(children == excluded));
            testCase.verifyEqual(excluded.LineWidth, 1.2);

            v.highlight([]);
            v.markExcluded([]);
            testCase.verifyTrue(all(isnan(mark.YData)));
            testCase.verifyEqual(legendText(testCase), "Calibration · 12");
            testCase.verifyError(@() v.highlight(13), 'patworks:app:SpectrumIndex');
            testCase.verifyError(@() v.highlight(1.5), 'patworks:app:SpectrumIndex');
            testCase.verifyError(@() v.setData(X, axisValues(1:5)), 'patworks:app:AxisSize');
        end

        function cohortsGetTheirColoursAndLegendEntries(testCase)
            [X, axisValues] = exampleSpectra(12, 61);
            cohorts = [repmat("Calibration", 5, 1); repmat("Test", 4, 1); repmat("Validation", 3, 1)];
            v = testCase.view();
            v.setData(X, axisValues, Cohort=cohorts);
            testCase.verifyEqual(v.Cohorts, ["Calibration", "Test", "Validation"]);
            testCase.verifyEqual(legendText(testCase), ["Calibration · 5", "Test · 4", "Validation · 3"]);
            colors = patworks.plotting.Style.DatasetColors;
            spectra = findall(v.Axes, 'Tag', 'PATworksSpectra');
            testCase.verifyNumElements(spectra, 3);
            drawn = cell2mat(arrayfun(@(h) h.Color(1:3), spectra, 'UniformOutput', false));
            expected = [validatecolor(colors.train); validatecolor(colors.test); validatecolor(colors.val)];
            testCase.verifyEqual(sortrows(drawn), sortrows(expected), AbsTol=1e-12);
            testCase.verifyEqual(sort(drawnLines(v)), sort(reshape(X, 1, [])));
            % Without new cohorts the rows keep theirs.
            v.setData(2 * X, axisValues);
            testCase.verifyEqual(legendText(testCase), ["Calibration · 5", "Test · 4", "Validation · 3"]);
            testCase.verifyError(@() v.setData(X, axisValues, Cohort=["a", "b"]), 'patworks:app:CohortSize');

            % Coloured by a value, the line style still shows the cohort
            % (no markers: at fixed positions they read as spikes).
            byValue = testCase.view(ColorValues=(1:12).');
            byValue.setData(X, axisValues, Cohort=cohorts);
            keys = findall(byValue.Axes, 'Tag', 'PATworksCohortKey');
            testCase.verifyEqual(sort(string(get(keys, 'LineStyle'))), sort(["-"; "--"; "-."]));
            testCase.verifyEqual(unique(string(get(keys, 'Marker'))), "none");
            spectra = findall(byValue.Axes, 'Tag', 'PATworksSpectra');
            testCase.verifyEqual(unique(string(get(spectra, 'Marker'))), "none");
            testCase.verifyEqual(sort(unique(string(get(spectra, 'LineStyle')))), sort(["-"; "--"; "-."]));
            testCase.verifyEqual(sort(drawnLines(byValue)), sort(reshape(X, 1, [])));

            % setColorValues switches between value and cohort colours in place.
            byValue.setColorValues([]);
            spectra = findall(byValue.Axes, 'Tag', 'PATworksSpectra');
            testCase.verifyNumElements(spectra, 3);
            testCase.verifyEqual(unique(string(get(spectra, 'LineStyle'))), "-");
            testCase.verifyEqual(sort(drawnLines(byValue)), sort(reshape(X, 1, [])));
            byValue.setColorValues((1:12).');
            testCase.verifyGreaterThan(numel(findall(byValue.Axes, 'Tag', 'PATworksSpectra')), 3);
        end

        function wavenumberAxesRunFromHighToLow(testCase)
            v = testCase.view(XLabel="Raman shift (cm⁻¹)");
            testCase.verifyEqual(string(v.Axes.XDir), "reverse");
            testCase.verifyTrue(patworks.app.internal.SpectraView.isWavenumber("Wavenumber (cm-1)"));
            testCase.verifyFalse(patworks.app.internal.SpectraView.isWavenumber("Wavelength (nm)"));
            forced = testCase.view(XLabel="Wavelength (nm)", ReverseX=true);
            testCase.verifyEqual(string(forced.Axes.XDir), "reverse");
        end

        function clicksAndBrushesFireEvents(testCase)
            [X, axisValues] = exampleSpectra(12, 61);
            v = testCase.view();
            v.setData(X, axisValues);
            store = containers.Map('KeyType', 'char', 'ValueType', 'any');
            names = ["SpectrumClicked", "SpectraBrushed", "RangeBrushed"];
            listeners = arrayfun(@(name) event.listener(v, name, ...
                @(~, data) recordInto(store, name, data)), names, 'UniformOutput', false);
            testCase.addTeardown(@() cellfun(@delete, listeners));

            index = v.clickAt(axisValues(30), X(4, 30));
            testCase.verifyEqual(index, 4);
            testCase.verifyEqual(store('SpectrumClicked').Indices, 4);

            % A box at one axis value around the highest spectrum only.
            top = X(:, 20);
            [~, highest] = max(top);
            gap = min(top(highest) - top(setdiff(1:12, highest)));
            found = v.brush(axisValues([20 20]), top(highest) + [-gap / 2, gap / 2]);
            testCase.verifyEqual(found, highest);
            testCase.verifyEqual(store('SpectraBrushed').Indices, highest);
            every = v.brush(axisValues([1 end]), [-Inf Inf]);
            testCase.verifyEqual(every, 1:12);

            range = v.brushRange([1600 1400]);
            testCase.verifyEqual(range, [1400 1600]);
            testCase.verifyEqual(store('RangeBrushed').Range, [1400 1600]);
            testCase.verifyClass(store('RangeBrushed'), 'patworks.app.internal.SpectraEventData');
        end

        function excludedSpectraAreDashedOnTopOfTheOthers(testCase)
            [X, axisValues] = exampleSpectra(12, 61);
            v = testCase.view();
            v.setData(X, axisValues);
            v.markExcluded([5 9]);
            % Out of the cohort line, into one grey dashed line on top.
            testCase.verifyEqual(sort(drawnLines(v)), sort(reshape(X(setdiff(1:12, [5 9]), :), 1, [])));
            mark = findall(v.Axes, 'Tag', 'PATworksExcludedMark');
            T = patworks.app.internal.AppTheme;
            testCase.verifyEqual(mark.Color(1:3), T.Excluded, AbsTol=1e-12);
            testCase.verifyEqual(mark.YData(~isnan(mark.YData)), reshape(X([5 9], :).', 1, []));
            children = allchild(v.Axes);
            groups = findall(v.Axes, 'Tag', 'PATworksSpectra');
            testCase.verifyLessThan(find(children == mark), min(find(ismember(children, groups)))); %#ok<MXFND>
            testCase.verifyEqual(T.Excluded, [107 114 128] / 255);
            testCase.verifyEqual(legendText(testCase), ["Calibration · 10", "Excluded · 2"]);
            v.markExcluded([]);
            testCase.verifyEqual(sort(drawnLines(v)), sort(reshape(X, 1, [])));

            % Above the budget the view shows its density view until settled.
            dense = testCase.view(LineBudget=100);
            dense.setData(X, axisValues);
            dense.settle();
            dense.markExcluded(3);
            testCase.verifyEqual(dense.Mode, "density");
            dense.settle();
            testCase.verifyEqual(sort(drawnLines(dense)), sort(reshape(X(setdiff(1:12, 3), :), 1, [])));
        end

        function rangesAreShadedClippedAndReused(testCase)
            [X, axisValues] = exampleSpectra(6, 61);   % axis 1100..2300
            v = testCase.view();
            v.setData(X, axisValues);
            v.shadeRanges([1500 1400; 2200 2600]);
            testCase.verifyEqual(v.ShadedRanges, [1400 1500; 2200 2600]);
            regions = findall(v.Axes, 'Tag', 'PATworksCutRange');
            testCase.assertNumElements(regions, 2);
            values = sortrows(cell2mat(get(regions, {'Value'})));
            testCase.verifyEqual(values, [1400 1500; 2200 2300]);
            v.shadeRanges([1200 1300]);
            again = findall(v.Axes, 'Tag', 'PATworksCutRange');
            testCase.verifyNumElements(again, 2, 'The bands are reused.');
            shown = again(arrayfun(@(r) logical(r.Visible), again));
            testCase.assertNumElements(shown, 1);
            testCase.verifyEqual(shown.Value, [1200 1300]);
            testCase.verifyEqual(legendText(testCase), ["Calibration · 6", "Cut · 1200–1300"]);
            % Outside the axis: nothing to shade, nothing in the legend.
            v.shadeRanges([3000 3100]);
            testCase.verifyFalse(any(arrayfun(@(r) logical(r.Visible), again)));
            testCase.verifyEqual(legendText(testCase), "Calibration · 6");
            v.setGuide(0.5);
            testCase.verifyEqual(legendText(testCase), ["Calibration · 6", "Guide · 0.5"]);
            % Excluded spectra are grey and dashed: the guide is dotted.
            guide = findall(v.Axes, '-regexp', 'Tag', '^PATworksGuide');
            testCase.verifyEqual(unique(string(get(guide, 'LineStyle'))), ":");
            v.setGuide([]);
            testCase.verifyEqual(legendText(testCase), "Calibration · 6");
            v.shadeRanges([]);
            testCase.verifyEqual(v.ShadedRanges, zeros(0, 2));
            testCase.verifyError(@() v.shadeRanges([1 2 3]), 'patworks:app:RangeSize');
        end

        function gesturesCarryAdditiveAndRangeModeStopsPanning(testCase)
            [X, axisValues] = exampleSpectra(12, 61);
            v = testCase.view();
            v.setData(X, axisValues);
            store = containers.Map('KeyType', 'char', 'ValueType', 'any');
            listeners = arrayfun(@(name) event.listener(v, name, ...
                @(~, data) recordInto(store, name, data)), ["SpectrumClicked", "SpectraBrushed"], ...
                'UniformOutput', false);
            testCase.addTeardown(@() cellfun(@delete, listeners));
            v.clickAt(axisValues(30), X(4, 30));
            testCase.verifyFalse(store('SpectrumClicked').Additive);
            v.clickAt(axisValues(30), X(4, 30), true);
            testCase.verifyTrue(store('SpectrumClicked').Additive);
            v.brush(axisValues([1 end]), [-Inf Inf], true);
            testCase.verifyTrue(store('SpectraBrushed').Additive);
            testCase.verifyFalse(patworks.app.internal.SpectraEventData(1, []).Additive);

            testCase.verifyTrue(v.Interactive);
            v.setRangeMode(true);
            testCase.verifyTrue(v.RangeMode);
            testCase.verifyFalse(v.Interactive, 'A drag brushes: no native pan.');
            testCase.verifyTrue(isappdata(v.Axes, 'PATworksInteractionsOff'));
            v.setRangeMode(false);
            testCase.verifyTrue(v.Interactive);
            testCase.verifyFalse(isappdata(v.Axes, 'PATworksInteractionsOff'));
        end

        function mouseGesturesActOnRelease(testCase)
            % The press, drag and release handlers, driven through the
            % test seam simulateGesture (fig.SelectionType and axes points
            % given instead of read from a mouse).
            [X, axisValues] = exampleSpectra(12, 61);
            v = testCase.view();
            v.setData(X, axisValues);
            fig = testCase.Figure;
            store = containers.Map('KeyType', 'char', 'ValueType', 'any');
            listeners = arrayfun(@(name) event.listener(v, name, ...
                @(~, data) recordInto(store, name, data)), ...
                ["SpectrumClicked", "SpectraBrushed", "RangeBrushed"], 'UniformOutput', false);
            testCase.addTeardown(@() cellfun(@delete, listeners));

            % A click (press and release without moving) picks a spectrum.
            v.simulateGesture("normal", [axisValues(30), X(4, 30)]);
            testCase.verifyEqual(store('SpectrumClicked').Indices, 4);
            testCase.verifyFalse(store('SpectrumClicked').Additive);
            testCase.verifyEmpty(fig.WindowButtonUpFcn, 'The release restores the figure callbacks.');
            % A drag pans: it selects nothing.
            remove(store, 'SpectrumClicked');
            v.simulateGesture("normal", [axisValues(30), X(4, 30)], [axisValues(40), X(4, 30)]);
            testCase.verifyFalse(isKey(store, 'SpectrumClicked'));
            % Shift+click adds a spectrum; Shift+drag adds those in the box.
            v.simulateGesture("extend", [axisValues(30), X(5, 30)]);
            testCase.verifyEqual(store('SpectrumClicked').Indices, 5);
            testCase.verifyTrue(store('SpectrumClicked').Additive);
            v.simulateGesture("extend", [axisValues(1), -10], [axisValues(end), 10]);
            testCase.verifyEqual(store('SpectraBrushed').Indices, 1:12);
            testCase.verifyTrue(store('SpectraBrushed').Additive);
            box = findall(v.Axes, 'Tag', 'PATworksBrushBox');
            testCase.assertNumElements(box, 1);
            testCase.verifyEqual(string(box.Visible), "off", 'The box goes with the release.');
            testCase.verifyTrue(v.Interactive, 'Panning is back after the gesture.');

            % Right-drag brushes a range; a right click without a move does not.
            v.simulateGesture("alt", [1300, 0], [1500, 0]);
            testCase.verifyEqual(store('RangeBrushed').Range, [1300 1500]);
            remove(store, 'RangeBrushed');
            v.simulateGesture("alt", [1300, 0]);
            testCase.verifyFalse(isKey(store, 'RangeBrushed'));
            % In range mode a plain drag is a range too.
            v.setRangeMode(true);
            v.simulateGesture("normal", [1700, 0], [1600, 0]);
            testCase.verifyEqual(store('RangeBrushed').Range, [1600 1700]);
            testCase.verifyFalse(v.Interactive);
            v.setRangeMode();
            testCase.verifyTrue(v.RangeMode, 'The default is on.');
            v.setRangeMode(false);

            % While dragging, the box or band is drawn, clipped to the axis.
            v.simulateGesture("extend", [axisValues(1), 0], [axisValues(10), 1], Release=false);
            testCase.verifyEqual(string(box.Visible), "on");
            testCase.verifyEqual(box.XData(:).', axisValues([1 10 10 1]));
            testCase.verifyEqual(box.YData(:).', [0 0 1 1]);
            testCase.verifyFalse(v.Interactive, 'No panning while brushing.');
            % A new press before the release arrived keeps the callbacks
            % saved by the first one; the band of a range spans the plot.
            v.simulateGesture("alt", [1000, 0], [1500, 0], Release=false);
            testCase.verifyEqual(box.XData(:).', [1100 1500 1500 1100]);
            testCase.verifyEqual(box.YData(:).', v.Axes.YLim([1 1 2 2]));
            fig.WindowButtonUpFcn(fig, []);   % the release, through the figure
            testCase.verifyEmpty(fig.WindowButtonUpFcn);
            testCase.verifyEmpty(fig.WindowButtonMotionFcn);
            testCase.verifyEqual(string(box.Visible), "off");

            % Double-click resets the view, or runs ResetFcn.
            v.Axes.XLim = [1200 1300];
            v.simulateGesture("open", [1250, 0]);
            testCase.verifyEqual(string(v.Axes.XLimMode), "auto");
            v.ResetFcn = @() recordInto(store, 'Reset', true);
            v.simulateGesture("open", [1250, 0]);
            testCase.verifyTrue(isKey(store, 'Reset'));
            % Another button does nothing.
            count = store.Count;
            v.simulateGesture("other", [1250, 0], [1300, 0]);
            testCase.verifyEqual(store.Count, count);

            % The figure callbacks themselves: press, drag, release.
            v.setRangeMode(true);
            v.Axes.ButtonDownFcn(v.Axes, []);
            testCase.verifyNotEmpty(fig.WindowButtonUpFcn);
            fig.WindowButtonMotionFcn(fig, []);
            fig.WindowButtonUpFcn(fig, []);
            testCase.verifyEmpty(fig.WindowButtonUpFcn);
            v.setRangeMode(false);
            v.Axes.ButtonDownFcn(v.Axes, []);
            fig.WindowButtonUpFcn(fig, []);
            testCase.verifyEmpty(fig.WindowButtonUpFcn);
        end

        function clicksFindNothingWhereThereIsNothing(testCase)
            empty = testCase.view();
            testCase.verifyEmpty(empty.clickAt(1, 1));
            testCase.verifyEmpty(empty.brush([0 1], [0 1]));
            testCase.verifyEqual(patworks.app.internal.SpectraEventData().Indices, zeros(1, 0));
            testCase.verifyEmpty(patworks.app.internal.SpectraEventData().Range);

            % A column that is NaN in every spectrum: no spectrum there.
            [X, axisValues] = exampleSpectra(6, 30);
            X(:, 10) = NaN;
            v = testCase.view();
            v.setData(X, axisValues);
            testCase.verifyEmpty(v.clickAt(axisValues(10), 1));
            testCase.verifyEqual(v.NonFinite, false(6, 1), 'A gap column is not a NaN spectrum.');
            testCase.verifyEqual(v.clickAt(axisValues(11), X(2, 11)), 2);

            % In the density view only the spectra drawn as lines count.
            dense = testCase.view(LineBudget=10, NumAtypical=0);
            dense.setData(X, axisValues);
            testCase.verifyEqual(dense.Mode, "density");
            testCase.verifyEmpty(dense.clickAt(axisValues(11), X(2, 11)));
            dense.highlight(3);
            testCase.verifyEqual(dense.clickAt(axisValues(11), X(2, 11)), 3);
        end

        function degenerateDataStillDraws(testCase)
            % Infinite, constant and all-NaN values, a constant axis, a
            % cohort of its own colour, constant or missing colour values.
            dense = testCase.view(LineBudget=1);
            dense.setData([Inf -Inf 1 2; 3 Inf 4 5], [1 2 3 4]);
            testCase.verifyEqual(dense.Mode, "density");
            dense.setPrompt("Waiting");
            dense.shadeRanges([2 3]);
            testCase.verifyEmpty(findall(dense.Axes, 'Tag', 'PATworksCutRange'), ...
                'No band while the prompt shows.');
            dense.setPrompt("Waiting");
            dense.setPrompt("");
            dense.setPrompt("");
            testCase.verifyEqual(dense.Mode, "density");
            testCase.verifyNumElements(findall(dense.Axes, 'Tag', 'PATworksCutRange'), 1);
            dense.setData(inf(2, 4), [1 2 3 4]);
            testCase.verifyEqual(dense.NonFinite, true(2, 1));
            dense.setData(ones(3, 4), [5 5 5 5]);
            testCase.verifyEqual(dense.Mode, "density");

            flat = testCase.view();
            flat.setData(ones(2, 3), [1 2 3]);
            testCase.verifyEqual(flat.Axes.YLim, [0.95 1.05], AbsTol=1e-12);
            flat.setData(nan(2, 3), [1 2 3]);
            flat.showAllLines();
            testCase.verifyEqual(flat.Mode, "lines");

            [X, axisValues] = exampleSpectra(4, 20);
            other = testCase.view();
            other.setData(X, axisValues, Cohort=["Batch A"; "Batch A"; "Batch B"; "Batch B"]);
            testCase.verifyEqual(reshape(string(other.Axes.Legend.String), 1, []), ["Batch A · 2", "Batch B · 2"]);
            other.markExcluded(1:4);
            testCase.verifyEqual(other.Excluded, 1:4);
            delete(other);

            constant = testCase.view(ColorValues=ones(4, 1));
            constant.setData(X, axisValues);
            testCase.verifyTrue(constant.ColoredByValue);
            delete(constant);
            missing = testCase.view(ColorValues=nan(4, 1));
            missing.setData(X, axisValues);
            testCase.verifyFalse(missing.ColoredByValue);
        end

        function atypicalRankingPutsNonFiniteFirst(testCase)
            X = [0 0 0.1; 1 1 1; 0 0 0.5; 0 NaN 0; 0.4 0.4 0.4];
            % Median spectrum of the finite values per column: [0 0.2 0.4];
            % squared distances 0.13, 2.0, 0.05, (NaN row), 0.20.
            order = patworks.app.internal.SpectraView.rankAtypical(X);
            testCase.verifyEqual(order, [4 2 5 1 3]);
        end

        function dataTipsNameTheSample(testCase)
            [X, axisValues] = exampleSpectra(6, 30);
            ids = "S" + string(1:6).';
            v = testCase.view(XLabel="Wavelength (nm)", YLabel="Absorbance");
            v.setData(X, axisValues, SampleIDs=ids);
            spectra = findall(v.Axes, 'Tag', 'PATworksSpectra');
            rows = spectra.DataTipTemplate.DataTipRows;
            testCase.verifyEqual(string({rows.Label}), ["Sample", "Wavelength (nm)", "Absorbance"]);
            values = rows(1).Value;
            testCase.verifyNumElements(values, numel(spectra.XData));
            testCase.verifyEqual(string(values(numel(axisValues) + 2)), "S2");
            testCase.verifyError(@() v.setData(X, axisValues, SampleIDs="S1"), 'patworks:app:SampleIDs');
        end

        function promptReplacesThePlot(testCase)
            [X, axisValues] = exampleSpectra(6, 30);
            v = testCase.view(Tag="Lower");
            v.setPrompt("Add a step to see the preprocessed spectra");
            testCase.verifyEqual(string(v.PromptLabel.Visible), "on");
            testCase.verifyEqual(string(v.PromptLabel.Tag), "LowerPrompt");
            testCase.verifyEqual(string(v.PromptLabel.String), "Add a step to see the preprocessed spectra");
            testCase.verifyEqual(string(v.Axes.Visible), "off");
            testCase.verifyEqual(string(v.Axes.Toolbar.Visible), "off", 'No button above the prompt.');
            v.setData(X, axisValues);
            testCase.verifyEqual(string(v.Axes.Toolbar.Visible), "on");
            testCase.verifyEqual(v.Prompt, "");
            testCase.verifyEqual(string(v.PromptLabel.Visible), "off");
            testCase.verifyEqual(string(v.Axes.Visible), "on");
            testCase.verifyEqual(string(findall(v.Axes, 'Tag', 'PATworksSpectra').Visible), "on");

            % The prompt again hides the spectra; clearing it shows them.
            v.setPrompt("Nothing to show");
            testCase.verifyEqual(string(findall(v.Axes, 'Tag', 'PATworksSpectra').Visible), "off");
            testCase.verifyEqual(string(v.Axes.Legend.Visible), "off");
            v.setPrompt("");
            testCase.verifyEqual(string(findall(v.Axes, 'Tag', 'PATworksSpectra').Visible), "on");
            testCase.verifyEqual(string(v.Axes.Legend.Visible), "on");
        end

        function stackedViewsShareOneTiledLayout(testCase)
            % Two views in one tiledlayout(2, 1): MATLAB lines up their x
            % axes, whatever the y labels, at any window size.
            %
            % Not a resize test: setting Figure.Position on a hidden window
            % does not reflow its grid in CI, so a window is made at each
            % size. Resizing is an owner check on a real display
            % (docs/design/REVIEW_LOOP.md).
            [X, axisValues] = exampleSpectra(6, 30);
            for extent = [1024 600; 640 480; 1280 800].'
                fig = uifigure('Visible', 'off', 'Position', [100 100 extent.']);
                testCase.addTeardown(@() delete(fig(isvalid(fig))));
                holder = uipanel(uigridlayout(fig, [1 1]));
                stack = tiledlayout(holder, 2, 1, 'TileSpacing', 'compact', 'Padding', 'compact');
                upper = patworks.app.internal.SpectraView(stack, YLabel="Absorbance");
                testCase.addTeardown(@() deleteView(upper));
                lower = patworks.app.internal.SpectraView(stack, YLabel="After step 2 (a longer label)", ...
                    XLabel="Wavelength (nm)");
                testCase.addTeardown(@() deleteView(lower));
                upper.setData(X, axisValues);
                lower.setData(1e4 * X, axisValues);
                testCase.verifySameHandle(upper.Axes.Parent, stack);
                testCase.verifySameHandle(lower.Axes.Parent, stack);
                testCase.verifyEmpty(upper.Panel, 'A view in a shared layout makes no panel.');
                [box, pane] = settledWidths(upper.Axes, holder);
                where = sprintf(' at %dx%d (plot box %.0f px, pane %.0f px)', extent, box(3), pane(3));
                % The pane has been laid out, not left at a default size.
                testCase.assertGreaterThan(pane(3), 0.8 * fig.Position(3), "Pane laid out" + where);
                top = upper.Axes.InnerPosition;
                bottom = lower.Axes.InnerPosition;
                testCase.verifyEqual(bottom([1 3]), top([1 3]), "x axes aligned" + where, AbsTol=1e-6);
                testCase.verifyGreaterThan(top(2), bottom(2) + bottom(4));
                % The plot box fills most of the pane, in pixels, once the
                % layout has settled. The y label, the tick labels and the
                % compact padding take about a third at 640 px, less when
                % wider: 0.6 still catches the wide empty gutters the
                % pixel-gutter layout drew (about 0.45 of the pane).
                testCase.verifyGreaterThan(box(3) / pane(3), 0.6, "Plot width / pane width" + where);
                % Deleting one view leaves the other and the layout.
                delete(upper);
                testCase.verifyTrue(isvalid(stack));
                testCase.verifyTrue(isvalid(lower.Axes));
                delete(fig);
            end
        end

        function colourScaleSpansTheStack(testCase)
            stack = tiledlayout(uipanel(testCase.Parent), 2, 1);
            upper = patworks.app.internal.SpectraView(stack, ColorValues=(1:12).');
            testCase.addTeardown(@() deleteView(upper));
            lower = patworks.app.internal.SpectraView(stack, ColorValues=(1:12).');
            testCase.addTeardown(@() deleteView(lower));
            scale = patworks.app.internal.ColorScale([upper.Axes, lower.Axes], [1 12], "API", Tag="Scale");
            testCase.addTeardown(@() delete(scale));
            bars = findall(testCase.Figure, 'Type', 'colorbar');
            testCase.assertNumElements(bars, 1);
            testCase.verifyEqual(string(bars.Label.String), "API");
            testCase.verifyEqual(bars.Limits, [1 12]);
            testCase.verifyEqual(string(bars.Tag), "Scale");
            % In the east tile, beside both plots; the same colours in both axes.
            testCase.verifyEqual(string(bars.Layout.Tile), "east");
            testCase.verifyEqual(upper.Axes.CLim, [1 12]);
            testCase.verifyEqual(lower.Axes.CLim, [1 12]);
            testCase.verifyEqual(upper.Axes.Colormap, lower.Axes.Colormap);
            scale.setLimits([0 5]);
            testCase.verifyEqual(upper.Axes.CLim, [0 5]);
            testCase.verifyEqual(lower.Axes.CLim, [0 5]);
            drawnow;
            top = upper.Axes.InnerPosition;
            bottom = lower.Axes.InnerPosition;
            testCase.verifyEqual(bottom([1 3]), top([1 3]), AbsTol=1e-6);
        end

        function verticalRangeFollowsTheVisibleAxisRange(testCase)
            [X, axisValues] = exampleSpectra(12, 61);
            v = testCase.view();
            v.setData(X, axisValues);
            xlim(v.Axes, [1400 1600]);
            v.Axes.XAxis.LimitsChangedFcn(v.Axes.XAxis, []);
            visible = X(:, axisValues >= 1400 & axisValues <= 1600);
            testCase.verifyEqual(v.Axes.YLim, paddedRange(visible), AbsTol=1e-12);
            v.resetView();
            testCase.verifyEqual(string(v.Axes.XLimMode), "auto");
        end

        function verticalEndsAreFreeOfTicks(testCase)
            % A tick label at the lower end ran into the first label of a
            % tight x axis, one at the upper end into the info line. Every
            % tick that 2 to 12 steps can give is 3 % off both ends, and
            % the data keep 4 to 10 % of room.
            stream = RandStream('mt19937ar', 'Seed', 3);
            for k = 1:200
                low = 10 ^ (6 * rand(stream) - 3) * (rand(stream) - 0.5);
                high = low + 10 ^ (6 * rand(stream) - 3);
                limits = patworks.app.internal.openLimits(low, high);
                room = [low - limits(1), limits(2) - high] / (high - low);
                testCase.verifyGreaterThanOrEqual(room, 0.04 - 1e-6);
                testCase.verifyLessThanOrEqual(room, 0.10 + 1e-6);
                for step = reshape([1; 2; 5] .* 10 .^ (-5:5), 1, [])
                    if (high - low) / step >= 2 && (high - low) / step <= 12
                        ticks = ceil(limits(1) / step):floor(limits(2) / step);
                        testCase.verifyGreaterThan(ticks(1) * step - limits(1), 0.0299 * (high - low));
                        testCase.verifyGreaterThan(limits(2) - ticks(end) * step, 0.0299 * (high - low));
                    end
                end
            end
            % Equal room on both sides keeps zero in the middle.
            limits = patworks.app.internal.openLimits(-0.14, 0.14);
            testCase.verifyEqual(limits(1), -limits(2));
            % Ticks of a colour bar: round, few, and set before the layout measures them.
            testCase.verifyEqual(patworks.app.internal.niceTicks([7.6 13.4]), 8:13);
            testCase.verifyEqual(patworks.app.internal.niceTicks([65.6 89.7]), 70:5:85);
            testCase.verifyEqual(patworks.app.internal.niceTicks([0.011 0.049]), 0.02:0.01:0.04, AbsTol=1e-12);
            testCase.verifyEmpty(patworks.app.internal.niceTicks([1 1]));
            for k = 1:200
                low = 1000 * (rand(stream) - 0.5);
                limits = low + [0, 10 ^ (6 * rand(stream) - 3)];
                ticks = patworks.app.internal.niceTicks(limits);
                testCase.verifyGreaterThanOrEqual(numel(ticks), 2);
                testCase.verifyLessThanOrEqual(numel(ticks), 6);
            end
        end

        function verticalFitUsesTheVisibleFiniteValues(testCase)
            % NaN, +Inf, -Inf and variables without a finite value do not
            % count; the range is that of the finite values in view.
            X = exampleSpectra(40, 300);
            X(3, 20) = NaN;
            X(4, 35) = Inf;
            X(5, 36) = -Inf;
            X(:, 101:140) = NaN;
            X(:, 150) = Inf;
            X(1:20, 151) = -Inf;
            v = testCase.view();
            v.setData(X, 1:300);
            testCase.verifyEqual(v.Axes.YLim, paddedRange(X), AbsTol=1e-12);
            for range = [10 40; 30 38; 90 120; 145 155; 151 151; 200 299].'
                v.Axes.XLim = [range(1) - 0.5, range(2) + 0.5];
                v.fitY();
                testCase.verifyEqual(v.Axes.YLim, paddedRange(X(:, range(1):range(2))), ...
                    sprintf('Variables %d to %d', range), AbsTol=1e-12);
            end
            % Nothing finite in view: the range stays as it was.
            before = v.Axes.YLim;
            v.Axes.XLim = [104.5 130.5];
            v.fitY();
            testCase.verifyEqual(v.Axes.YLim, before);
        end
    end

    methods (Access = private)
        function v = view(testCase, varargin)
            v = patworks.app.internal.SpectraView(testCase.Parent, varargin{:});
            testCase.addTeardown(@() deleteView(v));
        end
    end
end

function column = imageColumns(position, columns)
    % Density image column of each variable, as SpectraView bins them: an
    % evenly spaced axis wider than DensityColumns (600) in groups of
    % neighbouring variables from the low end of the axis, else by axis
    % value into COLUMNS equal bins.
    width = numel(position);
    steps = diff(position);
    even = all(abs(steps - steps(1)) <= 1e-6 * abs(steps(1)));
    group = 1;
    if even
        group = max(1, floor(width / 600));
    end
    if group > 1
        rank = 1:width;
        if steps(1) < 0
            rank = width:-1:1;
        end
        column = ceil(rank / group);
    else
        first = min(position);
        last = max(position);
        column = min(columns, 1 + floor((position - first) / (last - first) * columns));
    end
end

function [X, axisValues] = exampleSpectra(count, width)
    % Smooth spectra with scatter, offset and slope; no random numbers.
    axisValues = linspace(1100, 2300, width);
    sample = (1:count).';
    X = (1 + 0.1 * sample) .* exp(-((axisValues - 1500) / 120) .^ 2) + ...
        (0.5 + 0.3 * cos(sample)) .* exp(-((axisValues - 1900) / 80) .^ 2) + ...
        0.02 * sample + 1e-4 * sin(sample) .* (axisValues - 1100);
end

function limits = paddedRange(X)
    % The finite range of X with a margin of 4 % or a little more on both sides.
    values = X(isfinite(X));
    limits = patworks.app.internal.openLimits(min(values), max(values));
end

function values = drawnLines(v)
    % Vertices of the spectrum line objects, without the NaN separators.
    lines = findall(v.Axes, 'Tag', 'PATworksSpectra');
    values = zeros(1, 0);
    for k = numel(lines):-1:1
        y = lines(k).YData;
        values = [values, y(~isnan(y))]; %#ok<AGROW>
    end
end

function text = legendText(testCase)
    lgd = findall(testCase.Parent, 'Type', 'legend');
    testCase.assertNumElements(lgd, 1);
    text = reshape(string(lgd.String), 1, []);
end

function [box, pane] = settledWidths(ax, holder)
    % Pixel inner box of AX and pixel position of the pane HOLDER once the
    % layout has stopped changing: a hidden window lays out asynchronously,
    % after drawnow returns. An exportapp capture first makes the window lay
    % out, as in the gallery. Waits at most 3 s.
    layOut(ancestor(holder, 'figure'));
    previous = [NaN NaN];
    started = tic;
    while true
        drawnow;
        pause(0.1);
        units = ax.Units;
        ax.Units = 'pixels';
        box = ax.InnerPosition;
        ax.Units = units;
        pane = getpixelposition(holder, true);
        current = [box(3), pane(3)];
        if all(abs(current - previous) < 0.5) || toc(started) > 3
            return
        end
        previous = current;
    end
end

function layOut(fig)
    % Capture the window once (and discard the image) so that a hidden
    % window computes its layout.
    file = [tempname '.png'];
    cleanup = onCleanup(@() deleteIfThere(file));
    exportapp(fig, file);
    clear cleanup
end

function deleteIfThere(file)
    if isfile(file)
        delete(file);
    end
end

function recordInto(store, name, data)
    store(char(name)) = data;
end

function deleteView(v)
    if isvalid(v)
        delete(v);
    end
end
