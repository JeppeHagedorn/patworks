classdef AppSpectraViewTest < matlab.unittest.TestCase
    %AppSpectraViewTest - The app spectra panel keeps every spectrum visible within a vertex budget
    %   Lines within the budget; above it a density image to which every
    %   spectrum contributes, with the most atypical spectra as lines, and
    %   every line again once idle. Checked against closed forms (counts per
    %   column, the bins of an isolated spectrum), always in hidden figures.

    properties (Access = private)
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
            fig = uifigure('Visible', 'off');
            testCase.addTeardown(@() delete(fig));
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
            testCase.verifyEqual(string(v.TitleLabel.Text), "Raw");
            testCase.verifyEqual(string(v.TitleLabel.Tag), "RawTitle");
            testCase.verifyEqual(string(v.InfoLabel.Text), "12 spectra");
            testCase.verifyEqual(string(v.Axes.XLimitMethod), "tight");
            testCase.verifyEqual(string(v.Axes.YLabel.String), "Absorbance");
            lgd = findall(testCase.Parent, 'Type', 'legend');
            testCase.assertNumElements(lgd, 1);
            testCase.verifyEqual(string(lgd.String), "Train");
        end

        function aboveTheBudgetEverySpectrumIsInTheDensityImage(testCase)
            [X, axisValues] = exampleSpectra(40, 100);
            outlier = 7;
            X(outlier, :) = X(outlier, :) + 10;   % far above the others
            v = testCase.view(LineBudget=1000, IdleDelay=Inf);
            v.setData(X, axisValues);

            testCase.verifyEqual(v.Mode, "density");
            testCase.verifyLessThanOrEqual(v.NumVertices, v.NumAtypical * size(X, 2));
            counts = v.Density.Counts;
            % Every value lands in the image: each axis bin holds every spectrum.
            testCase.verifyEqual(sum(counts, 'all'), numel(X));
            testCase.verifyEqual(size(counts, 2), size(X, 2));
            testCase.verifyEqual(sum(counts, 1), repmat(size(X, 1), 1, size(X, 2)));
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
            testCase.verifySubstring(string(v.InfoLabel.Text), "Density of all 40 spectra");

            % Once idle, every spectrum is a line again.
            v.settle();
            testCase.verifyEqual(v.Mode, "lines");
            testCase.verifyEqual(v.NumVertices, numel(X));
            testCase.verifyEqual(drawnLines(v), reshape(X.', 1, []));
            testCase.verifyEqual(string(image.Visible), "off");
            testCase.verifyEmpty(v.Atypical);
        end

        function idleTimerSwitchesToLinesAndIsDeletedWithTheView(testCase)
            before = numel(timerfindall('Tag', 'PATworksSpectraViewIdle'));
            [X, axisValues] = exampleSpectra(30, 50);
            v = testCase.view(LineBudget=100, IdleDelay=0.05);
            v.setData(X, axisValues);
            testCase.verifyEqual(v.Mode, "density");
            testCase.verifyEqual(numel(timerfindall('Tag', 'PATworksSpectraViewIdle')), before + 1);

            deadline = tic;
            while v.Mode == "density" && toc(deadline) < 10
                pause(0.05);
            end
            testCase.verifyEqual(v.Mode, "lines");
            testCase.verifyEqual(drawnLines(v), reshape(X.', 1, []));

            delete(v);
            testCase.verifyEqual(numel(timerfindall('Tag', 'PATworksSpectraViewIdle')), before);
        end

        function editingAndAllLinesSwitchTheMode(testCase)
            [X, axisValues] = exampleSpectra(30, 50);
            v = testCase.view(LineBudget=100, IdleDelay=Inf);
            v.setData(X, axisValues);
            v.settle();
            testCase.verifyEqual(v.Mode, "lines");
            v.markEditing();
            testCase.verifyEqual(v.Mode, "density");
            testCase.verifyEqual(sum(v.Density.Counts, 'all'), numel(X));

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

        function selectedAndExcludedSpectraAreMarked(testCase)
            [X, axisValues] = exampleSpectra(12, 61);
            v = testCase.view();
            v.setData(X, axisValues);
            v.setSelected([3 3]);
            v.setExcluded(5);
            testCase.verifyEqual(v.Selected, 3);
            mark = findall(v.Axes, 'Tag', 'PATworksSelectionMark');
            testCase.verifyEqual(mark.YData(1:numel(axisValues)), X(3, :));
            excluded = findall(v.Axes, 'Tag', 'PATworksExcludedMark');
            testCase.verifyEqual(excluded.YData(1:numel(axisValues)), X(5, :));
            testCase.verifyEqual(string(excluded.LineStyle), "--");
            lgd = findall(testCase.Parent, 'Type', 'legend');
            testCase.verifyEqual(string(lgd.String), ["Train", "Selected", "Excluded"]);

            v.setSelected([]);
            v.setExcluded([]);
            testCase.verifyTrue(all(isnan(mark.YData)));
            lgd = findall(testCase.Parent, 'Type', 'legend');
            testCase.verifyEqual(string(lgd.String), "Train");
            testCase.verifyError(@() v.setSelected(13), 'patworks:app:SpectrumIndex');
            testCase.verifyError(@() v.setSelected(1.5), 'patworks:app:SpectrumIndex');
            testCase.verifyError(@() v.setData(X, axisValues(1:5)), 'patworks:app:AxisSize');
        end

        function colourValuesGiveLevelsAndAColorbar(testCase)
            [X, axisValues] = exampleSpectra(12, 61);
            y = (1:12).';
            v = testCase.view(ColorValues=y, ColorLabel="API");
            v.setData(X, axisValues);
            spectra = findall(v.Axes, 'Tag', 'PATworksSpectra');
            testCase.verifyGreaterThan(numel(spectra), 1);
            testCase.verifyLessThanOrEqual(numel(spectra), 12);
            testCase.verifyEqual(sort(drawnLines(v)), sort(reshape(X, 1, [])));
            testCase.verifyEqual(v.Axes.CLim, [1 12]);
            scale = findall(testCase.Parent, 'Type', 'colorbar');
            testCase.assertNumElements(scale, 1);
            testCase.verifyEqual(string(scale.Label.String), "API");

            missing = testCase.view(ColorValues=nan(12, 1));
            missing.setData(X, axisValues);
            line = findall(missing.Axes, 'Tag', 'PATworksSpectra');
            testCase.verifyEqual(line.Color(1:3), [0.6 0.6 0.6]);
        end

        function verticalRangeFollowsTheVisibleAxisRange(testCase)
            [X, axisValues] = exampleSpectra(12, 61);
            v = testCase.view();
            v.setData(X, axisValues);
            xlim(v.Axes, [1400 1600]);
            v.Axes.XAxis.LimitsChangedFcn(v.Axes.XAxis, []);
            visible = X(:, axisValues >= 1400 & axisValues <= 1600);
            span = max(visible, [], 'all') - min(visible, [], 'all');
            testCase.verifyEqual(v.Axes.YLim, ...
                [min(visible, [], 'all') - 0.04 * span, max(visible, [], 'all') + 0.04 * span], AbsTol=1e-12);
        end
    end

    methods (Access = private)
        function v = view(testCase, varargin)
            v = patworks.app.internal.SpectraView(testCase.Parent, varargin{:});
            testCase.addTeardown(@() deleteView(v));
        end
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

function values = drawnLines(v)
    % Vertices of the spectrum line objects, without the NaN separators.
    lines = findall(v.Axes, 'Tag', 'PATworksSpectra');
    values = zeros(1, 0);
    for k = numel(lines):-1:1
        y = lines(k).YData;
        values = [values, y(~isnan(y))]; %#ok<AGROW>
    end
end

function deleteView(v)
    if isvalid(v)
        delete(v);
    end
end
