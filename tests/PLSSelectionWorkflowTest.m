classdef PLSSelectionWorkflowTest < matlab.unittest.TestCase
    %PLSSelectionWorkflowTest - plsSelectionWorkflow is an ordinary, exact PLS selection
    %   Called directly, the selector must score the variables as the
    %   definitions do (VIP, selectivity ratio of the centred data, scaled
    %   coefficient), evaluated here with an independent deflation NIPALS, and
    %   keep the variables above the threshold or the TopK best. The batched
    %   scores selectionStability uses instead (batchedPLSSelection) must
    %   agree with the same definitions on every subsample. The comparison of
    %   whole selectionStability runs is in FastPLS1IntegrationTest.

    properties (TestParameter)
        scale = struct('centred', false, 'autoscaled', true)
        method = struct('vip', "vip", 'sr', "sr", 'coefficient', "coefficient")
    end

    methods (TestClassSetup)
        function addRoot(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function scoresFollowTheDefinitions(testCase, method, scale)
            [X, y] = syntheticData(50, 18, 3);
            selector = patworks.modelSelection.plsSelectionWorkflow(Method=method, ...
                NumComponents=3, Scale=scale, TopK=6);
            result = selector(X, y);
            expected = referenceScores(X, y, 3, scale, method);
            testCase.verifySize(result.FeatureScores, [1 18]);
            testCase.verifyEqual(result.FeatureScores, expected, AbsTol=1e-8 * max(abs(expected)));
            [~, order] = sort(expected, 'descend');
            mask = false(1, 18);
            mask(order(1:6)) = true;
            testCase.verifyEqual(result.SupportMask, mask);
            testCase.verifyEqual(result.SelectedIndices, find(mask));
            testCase.verifyEqual(result.Method, method);
            % the CONTEXT of selectionStability is accepted and ignored
            testCase.verifyEqual(selector(X, y, struct('TrainIndices', (1:50).')), result);
        end

        function thresholdAndDefaults(testCase)
            [X, y] = syntheticData(50, 18, 4);
            selector = patworks.modelSelection.plsSelectionWorkflow();    % VIP > 1, 2 LVs
            result = selector(X, y);
            expected = referenceScores(X, y, 2, false, "vip");
            testCase.verifyEqual(result.FeatureScores, expected, AbsTol=1e-8 * max(expected));
            testCase.verifyEqual(result.SupportMask, expected > 1);
            testCase.verifyEqual(mean(result.FeatureScores.^2), 1, AbsTol=1e-10);
            cut = median(referenceScores(X, y, 2, false, "coefficient"));
            byCoefficient = patworks.modelSelection.plsSelectionWorkflow(Method="coefficient", Threshold=cut);
            kept = byCoefficient(X, y);
            testCase.verifyEqual(nnz(kept.SupportMask), 9);
        end

        function spectralDataIsAccepted(testCase)
            d = patworks.datasets.load("beer");
            cal = d.role("calibration");
            selector = patworks.modelSelection.plsSelectionWorkflow(NumComponents=3, TopK=40);
            fromData = selector(cal);
            fromMatrix = selector(cal.X, cal.Y);
            testCase.verifyEqual(fromData.SupportMask, fromMatrix.SupportMask);
            testCase.verifyEqual(nnz(fromMatrix.SupportMask), 40);
        end

        function batchedScoresFollowTheDefinitions(testCase, method, scale)
            [X, y] = syntheticData(60, 25, 5);
            selector = patworks.modelSelection.plsSelectionWorkflow(Method=method, ...
                NumComponents=4, Scale=scale, TopK=5);
            description = functions(selector);
            spec = description.workspace{1}.spec;
            stream = RandStream('mrg32k3a', 'Seed', 6);
            resamples = cell(70, 1);                    % more than one chunk of 64
            for k = 1:70
                resamples{k} = sort(randperm(stream, 60, 45)).';
            end
            resamples{70} = 7;                          % a single row: not usable
            [scores, usable] = patworks.modelSelection.internal.batchedPLSSelection(spec, X, y, resamples);
            testCase.verifySize(scores, [70 25]);
            testCase.verifyEqual(usable, [true(69, 1); false]);
            for k = [1 2 33 64 65 69]
                rows = resamples{k};
                expected = referenceScores(X(rows, :), y(rows), 4, scale, method);
                testCase.verifyEqual(scores(k, :), expected, AbsTol=1e-8 * max(abs(expected)));
            end
        end

        function unusableSubsamplesAreFlagged(testCase)
            stream = RandStream('mrg32k3a', 'Seed', 7);
            X = randn(stream, 40, 12) + 2;
            y = X(:, 1) + 0.1 * randn(stream, 40, 1);
            X(1:30, 5) = 1.5;                           % constant within the first subsample
            resamples = {(1:30).', (5:40).', (1:2:40).'};
            spec = workflowSpec(Method="sr", NumComponents=2, TopK=3);
            [~, usable] = patworks.modelSelection.internal.batchedPLSSelection(spec, X, y, resamples);
            testCase.verifyEqual(usable, [false; true; true]);
            spec = workflowSpec(Method="coefficient", NumComponents=2, TopK=3);
            [~, usable] = patworks.modelSelection.internal.batchedPLSSelection(spec, X, y, resamples);
            testCase.verifyEqual(usable, [false; true; true]);
            % VIP needs no column variance: the weight of a constant column is 0
            spec = workflowSpec(Method="vip", NumComponents=2);
            [scores, usable] = patworks.modelSelection.internal.batchedPLSSelection(spec, X, y, resamples);
            testCase.verifyEqual(usable, [true; true; true]);
            testCase.verifyEqual(scores(1, 5), 0, AbsTol=1e-12);
            % more components than the subsample supports: left to the exact fit
            spec = workflowSpec(Method="vip", NumComponents=6);
            lowRank = repelem(randn(stream, 5, 12), 8, 1);
            [~, usable] = patworks.modelSelection.internal.batchedPLSSelection( ...
                spec, lowRank, y, {(1:40).', (1:30).'});
            testCase.verifyEqual(usable, [false; false]);
        end

        function invalidOptionsAreRejected(testCase)
            make = @patworks.modelSelection.plsSelectionWorkflow;
            testCase.verifyError(@() make(Method="sr"), 'patworks:featureSelection:ThresholdRequired');
            testCase.verifyError(@() make(Method="coefficient"), 'patworks:featureSelection:ThresholdRequired');
            testCase.verifyError(@() make(Threshold=1, TopK=5), 'patworks:featureSelection:InvalidTopK');
            testCase.verifyError(@() make(TopK=[3 4]), 'patworks:featureSelection:InvalidTopK');
            testCase.verifyError(@() make(Threshold=[1 2]), 'patworks:featureSelection:InvalidThreshold');
            testCase.verifyError(@() make(Method="loadings"), 'MATLAB:validators:mustBeMember');
            testCase.verifyError(@() make(NumComponents=0), 'MATLAB:validators:mustBePositive');
            testCase.verifyError(@() make(Scale=1), 'MATLAB:validators:mustBeA');
            selector = make(TopK=30);
            [X, y] = syntheticData(20, 10, 8);
            testCase.verifyError(@() selector(X, y), 'patworks:featureSelection:InvalidTopK');
            testCase.verifyError(@() selector(X), 'patworks:featureSelection:MissingResponse');
        end
    end
end

function spec = workflowSpec(varargin)
    % The description selectionStability reads from a workflow handle.
    selector = patworks.modelSelection.plsSelectionWorkflow(varargin{:});
    description = functions(selector);
    spec = description.workspace{1}.spec;
end

function [X, y] = syntheticData(n, p, seed)
    stream = RandStream('mrg32k3a', 'Seed', seed);
    scores = randn(stream, n, 6);
    loadings = randn(stream, 6, p);
    X = scores * loadings + 0.3 * randn(stream, n, p) + 3;
    X(:, 2) = 10 * X(:, 2);                     % unequal variances for Scale=true
    y = scores * [1; -0.5; 0.25; 0.3; 0; 0.1] + 0.3 * randn(stream, n, 1) + 7;
end

function scores = referenceScores(X, y, A, scale, method)
    % The three scores from their definitions, with a textbook deflation
    % NIPALS PLS1 (independent of the toolbox's PLS and of the batched engine).
    [n, p] = size(X);
    xm = mean(X, 1);
    ym = mean(y);
    sx = ones(1, p);
    sy = 1;
    if scale
        sx = std(X, 0, 1);
        sy = std(y);
    end
    E = (X - xm) ./ sx;
    f = (y - ym) / sy;
    W = zeros(p, A);
    P = zeros(p, A);
    T = zeros(n, A);
    q = zeros(A, 1);
    for a = 1:A
        w = E.' * f;
        w = w / norm(w);
        t = E * w;
        tt = t.' * t;
        loading = E.' * t / tt;
        q(a) = f.' * t / tt;
        E = E - t * loading.';
        f = f - t * q(a);
        W(:, a) = w;
        P(:, a) = loading;
        T(:, a) = t;
    end
    coefficients = (W / (P.' * W)) * q ./ sx.' * sy;      % units of X
    switch method
        case "vip"
            % Wold et al.: explained response sum of squares per component
            explained = (q.^2).' .* sum(T.^2, 1);
            scores = sqrt(p * sum(explained .* W.^2, 2) / sum(explained)).';
        case "coefficient"
            scores = abs(coefficients).' .* std(X, 0, 1) / std(y);
        otherwise
            % Rajalahti et al. (2009): target projection of the centred data
            Xc = X - xm;
            target = Xc * (coefficients / norm(coefficients));
            explained = (Xc.' * target).^2 / (target.' * target);
            total = sum(Xc.^2, 1).';
            scores = (explained ./ (total - explained)).';
    end
end
