classdef DOEDirectSearchTest < matlab.unittest.TestCase
    %DOEDirectSearchTest - Check the search for the best setting and its round step
    %   Expected values are closed forms, exact optima of random second-order
    %   surfaces (every face of the region solved, nothing searched) and
    %   refined dense grids; for limits on responses with categories, local
    %   optima of every combination of labels. All but the closed forms come from
    %   tests/fixtures/make_doe_direct_search_fixture.py, which also counts how
    %   often the search misses the optimum (option --study).
    properties (TestParameter)
        surfaceCase = {'box2', 'box2_condition', 'box3', 'box3_condition', ...
            'box5_condition', 'box8', 'mixture3', 'mixture4_condition', ...
            'bounded4', 'bounded5_condition', 'mixture_process5_condition', ...
            'two_mixtures6', 'categories4', 'categories5_condition', ...
            'mixture_category_process5_condition'}
        % Surfaces that a quadratic model describes exactly.
        fittedCase = {'box3_condition', 'bounded4', ...
            'categories5_condition', 'mixture_category_process5_condition'}
        goalCase = {'highest_yield', 'lowest_impurity', 'yield_with_limit', ...
            'impossible_limits', 'new_run_within_limits'}
        % One response up, two below a limit, with categories. A search from
        % 20 starts ends 27 % and 22 % of the range below the best setting.
        limitCase = {'limits_three_categories', 'limits_mixture_category_process'}
    end
    properties
        Reference
    end
    methods (TestClassSetup)
        function addProject(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.Reference = jsondecode(fileread(fullfile(root, 'tests', 'fixtures', ...
                'doe_direct_search_reference.json')));
        end
    end
    methods (Test)
        % --- Known optima ---------------------------------------------------
        function everyReferenceCaseIsTested(testCase)
            testCase.verifyEqual(sort(string({testCase.Reference.Cases.Name})), ...
                sort(string(testCase.surfaceCase)));
            testCase.verifyEqual(sort(string({testCase.Reference.Example.Best.Name})), ...
                sort(string(testCase.goalCase)));
            testCase.verifyEqual(sort(string({testCase.Reference.LimitCases.Name})), ...
                sort(string(testCase.limitCase)));
        end
        function reachesTheExactOptimum(testCase, surfaceCase)
            item = named(testCase.Reference.Cases, surfaceCase);
            schema = schemaOf(item);
            range = item.Largest - item.Smallest;
            testCase.assertEqual(surfaceValue(item, item.LargestAt.'), item.Largest, ...
                'AbsTol', 1e-9*range, 'The test evaluates another surface than the reference.');
            result = search(schema, @(x) surfaceValue(item, x), regionPoints(schema, 5000), ...
                ConstraintFcn=conditionOf(schema, item));
            testCase.verifyGreaterThan(result.Score, item.Largest - 1e-5*range);
            testCase.verifyLessThan(result.Score, item.Largest + 1e-9*range);
            testCase.verifyTrue(result.Converged);
            testCase.verifyAllowed(schema, item, result);
        end
        function searchesAFittedModel(testCase, fittedCase)
            % The model reproduces the surface, so its optimum is the exact one.
            item = named(testCase.Reference.Cases, fittedCase);
            schema = schemaOf(item);
            points = regionPoints(schema, 5000);
            runs = physical(schema, points(end-399:end, :));
            model = patworks.doe.fitResponseSurface(schema, runs, ...
                surfaceValue(item, points(end-399:end, :)), Model="quadratic");
            range = item.Largest - item.Smallest;
            testCase.assertLessThan(max(abs(model.Residuals)), 1e-8*range);
            result = search(schema, @(x) model.predict(physical(schema, x)), points, ...
                ConstraintFcn=conditionOf(schema, item));
            testCase.verifyEqual(result.Score, item.Largest, 'AbsTol', 1e-5*range);
            testCase.verifyEqual(model.predict(result.Setting), result.Score, 'AbsTol', 1e-9*range);
            testCase.verifyAllowed(schema, item, result);
        end
        function goalsOfTheExample(testCase, goalCase)
            % Two responses of one process, scored as a best-setting search
            % does: limits first, then the yield.
            example = testCase.Reference.Example;
            expected = named(example.Best, goalCase);
            [schema, model] = exampleModel(example);
            testCase.assertEqual(model.Coefficients, example.Coefficients, 'AbsTol', 1e-9);
            points = regionPoints(schema, 20000);
            predicted = model.predict(physical(schema, points));
            range = max(predicted, [], 1) - min(predicted, [], 1);
            testCase.verifyEqual(range, example.ResponseRange.', 'RelTol', 1e-9);
            scale = 1;
            switch goalCase
                case 'highest_yield'
                    score = @(x) column(model.predict(physical(schema, x)), 1);
                    scale = range(1);
                case 'lowest_impurity'
                    score = @(x) -column(model.predict(physical(schema, x)), 2);
                    scale = range(2);
                case 'yield_with_limit'
                    score = @(x) limitedYield(model, physical(schema, x), 1.3, range, false);
                case 'impossible_limits'
                    score = @(x) limitedYield(model, physical(schema, x), 0.5, range, false);
                otherwise
                    score = @(x) limitedYield(model, physical(schema, x), 1.3, range, true);
            end
            result = search(schema, score, points);
            testCase.verifyEqual(result.Score, expected.Score, 'AbsTol', 1e-5*scale);
            % The setting may differ where a limit runs along a flat ridge.
            testCase.verifyEqual(model.predict(result.Setting), expected.Predicted.', ...
                'AbsTol', 1e-3*range);
            testCase.verifyTrue(result.Converged);
        end
        function limitsWithCategories(testCase, limitCase)
            item = named(testCase.Reference.LimitCases, limitCase);
            schema = schemaOf(item);
            score = @(x) limitedScore(item, x);
            testCase.assertEqual(score(item.Coded.'), item.Score, 'AbsTol', 1e-8, ...
                'The test evaluates another score than the reference.');
            result = search(schema, score, regionPoints(schema, 20000));
            testCase.verifyEqual(result.Score, item.Score, 'AbsTol', 1e-5);
            testCase.verifyEqual(result.Coded, item.Coded.', 'AbsTol', 1e-2);
            testCase.verifyTrue(result.Converged);
        end
        function closedForms(testCase)
            box = boxOf(["x", "y"]);
            points = regionPoints(box, 5000);
            % A maximum inside the box.
            result = search(box, @(p) 10 - (p(:, 1) - 0.3).^2 - 2*(p(:, 2) + 0.4).^2, points);
            testCase.verifyEqual(result.Coded, [0.3 -0.4], 'AbsTol', 1e-3);
            testCase.verifyEqual(result.Score, 10, 'AbsTol', 1e-7);
            % x+y inside a circle: x = y = 1/2. A setting outside has no score.
            result = search(box, @inCircle, points);
            testCase.verifyEqual(result.Coded, [0.5 0.5], 'AbsTol', 2e-3);
            testCase.verifyEqual(result.Score, 1, 'AbsTol', 1e-5);
            % x+2y with x+y <= 1/2: the corner (-1/2, 1).
            result = search(box, @(p) p(:, 1) + 2*p(:, 2), points, ...
                ConstraintFcn=@(runs) runs.x + runs.y <= 0.5);
            testCase.verifyEqual(result.Coded, [-0.5 1], 'AbsTol', 1e-3);
            testCase.verifyEqual(result.Score, 1.5, 'AbsTol', 1e-5);
            % A kink: the smaller of 1-x and x-y^2 is largest at (1/2, 0).
            result = search(box, @(p) min(1 - p(:, 1), p(:, 1) - p(:, 2).^2), points);
            testCase.verifyEqual(result.Coded, [0.5 0], 'AbsTol', 5e-3);
            testCase.verifyEqual(result.Score, 0.5, 'AbsTol', 1e-5);
            % Blends of three parts.
            blend = mixtureOf([0 1; 0 1; 0 1]);
            points = regionPoints(blend, 5000);
            result = search(blend, @(p) 4*p(:, 1).*p(:, 2) + 1.2*p(:, 2).*p(:, 3), points);
            testCase.verifyEqual(result.Coded, [0.5 0.5 0], 'AbsTol', 1e-3);
            testCase.verifyEqual(result.Score, 1, 'AbsTol', 1e-6);
            result = search(blend, @(p) p(:, 1).*p(:, 2) + p(:, 2).*p(:, 3) + ...
                p(:, 1).*p(:, 3), points);
            testCase.verifyEqual(result.Coded, [1 1 1]/3, 'AbsTol', 1e-3);
            testCase.verifyEqual(sum(result.Coded), 1, 'AbsTol', 1e-14);
        end
        function oneFactor(testCase)
            schema = patworks.doe.FactorSchema("Time", Bounds=[10 60]);
            points = regionPoints(schema, 200);
            result = search(schema, @(x) -(x - 0.2).^2, points);
            testCase.verifyEqual(result.Setting.Time, 40, 'AbsTol', 0.01);
            result = search(schema, @(x) x, points, ConstraintFcn=@(runs) runs.Time <= 47.3);
            testCase.verifyEqual(result.Setting.Time, 47.3, 'AbsTol', 0.005);
            testCase.verifyLessThanOrEqual(result.Setting.Time, 47.3);
        end

        % --- Where the search starts and what it may change -------------------
        function takesTheHigherOfTwoTops(testCase)
            % The best two points lie on the lower, wider top.
            schema = boxOf(["x", "y"]);
            score = @(p) max(1 - 0.1*((p(:, 1) + 0.6).^2 + p(:, 2).^2), ...
                1.01 - 50*((p(:, 1) - 0.7).^2 + (p(:, 2) - 0.7).^2));
            points = [-0.6 0; -0.5 0; 0.68 0.68];
            result = search(schema, score, points, NumStarts=1);
            testCase.verifyEqual(result.Score, 1, 'AbsTol', 1e-12);
            result = search(schema, score, points);
            testCase.verifyEqual(result.Coded, [0.7 0.7], 'AbsTol', 1e-3);
            testCase.verifyEqual(result.Score, 1.01, 'AbsTol', 1e-6);
            testCase.verifyEqual(result.BestStart, 2);
            testCase.verifyEqual(result.StartScores, [1; 1.01], 'AbsTol', 1e-6, ...
                'The second point is too close to the first to be a start.');
        end
        function equalTopsGiveTheFirstPoint(testCase)
            schema = boxOf(["x", "y"]);
            result = search(schema, @(p) p(:, 1).*p(:, 2), [-1 1; 1 1; -1 -1]);
            testCase.verifyEqual(result.Coded, [1 1]);
            result = search(schema, @(p) ones(size(p, 1), 1), [0.5 0; -1 -1]);
            testCase.verifyEqual(result.Coded, [0.5 0]);
            testCase.verifyTrue(result.Converged);
        end
        function changesLabels(testCase)
            % All points have the first labels; the best pair is ("c", "z").
            schema = patworks.doe.FactorSchema(["x", "Base", "Acid"], ...
                Types=["continuous", "categorical", "categorical"], ...
                Bounds=[0 10; NaN NaN; NaN NaN], Levels={[], ["a", "b", "c"], ["y", "z"]});
            base = [0; 1; 2];
            acid = [0; 0.5];
            score = @(p) base(p(:, 2)) + acid(p(:, 3)) - (p(:, 1) - 0.4).^2;
            result = search(schema, score, [-1 1 1; 0 1 1; 1 1 1]);
            testCase.verifyEqual(result.Setting.Base, "c");
            testCase.verifyEqual(result.Setting.Acid, "z");
            testCase.verifyEqual(result.Setting.x, 7, 'AbsTol', 0.005);
            testCase.verifyEqual(result.Score, 2.5, 'AbsTol', 1e-6);
        end
        function blendWithoutFreedomIsKept(testCase)
            % The lower bounds sum to one, so only one blend is possible.
            schema = patworks.doe.FactorSchema(["A", "B", "C", "x"], ...
                Types=["mixture", "mixture", "mixture", "continuous"], ...
                Bounds=[0.2 0.4; 0.3 0.6; 0.5 0.9; 0 1]);
            result = search(schema, @(p) 5*p(:, 1) - (p(:, 4) + 0.6).^2, [0.2 0.3 0.5 0]);
            testCase.verifyEqual(result.Coded(1:3), [0.2 0.3 0.5], 'AbsTol', 1e-14);
            testCase.verifyEqual(result.Setting.x, 0.2, 'AbsTol', 5e-4);
        end

        % --- Cost, reproducibility and errors ---------------------------------
        function oneCallPerRound(testCase)
            schema = boxOf(["x", "y", "z"]);
            tally = containers.Map({'Calls', 'Rows'}, {0, 0});
            score = @(p) counted(tally, -sum((p - 0.1).^2, 2));
            points = regionPoints(schema, 1000);
            result = search(schema, score, points, MaxRounds=3);
            testCase.verifyEqual(result.NumRounds, 3);
            testCase.verifyFalse(result.Converged);
            testCase.verifyEqual(tally('Calls'), 4);
            testCase.verifyEqual(tally('Rows'), result.NumEvaluated);
            % 2*(25+3+3) trials from each start.
            numStarts = numel(result.StartScores);
            testCase.verifyGreaterThan(numStarts, 80);
            testCase.verifyLessThanOrEqual(numStarts, 480);
            testCase.verifyEqual(result.NumEvaluated, 1027 + 3*numStarts*62);
            % After round 10 the best 80 go on, with 2*(100+3+3) trials.
            result = search(schema, score, points, MaxRounds=12);
            testCase.verifyEqual(result.NumEvaluated, 1027 + 10*numStarts*62 + 2*80*212);
            % One start is never given up.
            result = search(schema, score, points, NumStarts=1);
            testCase.verifyTrue(result.Converged);
            testCase.verifyEqual(result.NumEvaluated, ...
                1027 + 10*62 + (result.NumRounds - 10)*212);
            result = search(schema, score, points);
            testCase.verifyTrue(result.Converged);
            testCase.verifyLessThan(result.NumRounds, 150);
        end
        function objectiveSeesAllowedSettingsOnly(testCase)
            schema = patworks.doe.FactorSchema(["Temperature", "pH"], Bounds=[20 80; 4 8]);
            score = @(p) insideOnly(schema, p);
            result = search(schema, score, regionPoints(schema, 1000), ...
                ConstraintFcn=@(runs) runs.Temperature + 10*runs.pH <= 110);
            testCase.verifyEqual(result.Score, 110, 'AbsTol', 1e-3);
            testCase.verifyLessThanOrEqual(result.Score, 110 + 1e-9);
        end
        function sameAnswerTwice(testCase)
            item = named(testCase.Reference.Cases, 'mixture_process5_condition');
            schema = schemaOf(item);
            points = regionPoints(schema, 1000);
            constraint = conditionOf(schema, item);
            before = rng;
            first = search(schema, @(x) surfaceValue(item, x), points, ConstraintFcn=constraint);
            testCase.verifyEqual(rng, before);
            second = search(schema, @(x) surfaceValue(item, x), points, ConstraintFcn=constraint);
            testCase.verifyEqual(second, first);
        end
        function identifiers(testCase)
            schema = boxOf(["x", "y"]);
            score = @(p) sum(p, 2);
            points = [0 0; 1 1];
            testCase.verifyError(@() search(schema, score, points, ConstraintFcn="x < y"), ...
                'patworks:doe:Constraint');
            testCase.verifyError(@() search(schema, score, points, ...
                ConstraintFcn=@(runs) (runs.x < 2).'), 'patworks:doe:Constraint');
            testCase.verifyError(@() search(schema, score, points, ...
                ConstraintFcn=@(runs) double(runs.x < 2)), 'patworks:doe:Constraint');
            testCase.verifyError(@() search(schema, score, points, ...
                ConstraintFcn=@(runs) runs.x > 2), 'patworks:doe:NoFeasibleRuns');
            testCase.verifyError(@() search(schema, @(p) NaN(size(p, 1), 1), points), ...
                'patworks:doe:NoFeasibleRuns');
            testCase.verifyError(@() search(schema, score, zeros(0, 2)), ...
                'patworks:doe:NoFeasibleRuns');
            testCase.verifyError(@() search(schema, score, [0 0 0]), 'patworks:doe:SearchInput');
            testCase.verifyError(@() search(schema, @(p) sum(p, 2).', points), ...
                'patworks:doe:SearchInput');
            testCase.verifyError(@() search(schema, @(p) p, points), 'patworks:doe:SearchInput');
            testCase.verifyError(@() search(schema, @(p) Inf(size(p, 1), 1), points), ...
                'patworks:doe:SearchInput');
        end

        % --- Round step -------------------------------------------------------
        function roundSteps(testCase)
            span = [40 3 50 1 0.2 7 100 1000 250 0.01];
            [step, digits] = patworks.doe.internal.niceStep(span);
            testCase.verifyEqual(step, [0.2 0.02 0.5 0.01 0.002 0.05 1 10 2 0.0001]);
            testCase.verifyEqual(digits, [1 2 1 2 3 2 0 -1 0 4]);
            % A column stays a column; one range gives one step.
            testCase.verifyEqual(patworks.doe.internal.niceStep([40; 3]), [0.2; 0.02]);
            testCase.verifyEqual(patworks.doe.internal.niceStep(99), 0.5);
        end
        function roundStepIsTheLargestThatFits(testCase)
            [lead, exponent] = meshgrid([1 1.3 2 3.7 5 7.1 9.99], -6:6);
            span = lead.*10.^exponent;
            [step, digits] = patworks.doe.internal.niceStep(span);
            testCase.verifyLessThanOrEqual(step./span, 0.01*(1 + 1e-8));
            % The next step up is 2, 2.5 or 2 times as large and does not fit.
            next = 2*step;
            twos = abs(step.*10.^digits - 2) < 1e-6;
            next(twos) = 2.5*step(twos);
            testCase.verifyGreaterThan(next./span, 0.01);
        end
        function multiplesAreCleanedByRounding(testCase)
            [step, digits] = patworks.doe.internal.niceStep([40 3 50 2000]);
            testCase.verifyEqual(round(283*step(1), digits(1)), 56.6);
            testCase.verifyEqual(round(334*step(2), digits(2)), 6.68);
            testCase.verifyEqual(round(105*step(3), digits(3)), 52.5);
            testCase.verifyEqual(round(17*step(4), digits(4)), 340);
        end
        function roundStepNeedsARange(testCase)
            testCase.verifyError(@() patworks.doe.internal.niceStep(0), ...
                'MATLAB:validators:mustBePositive');
            testCase.verifyError(@() patworks.doe.internal.niceStep(Inf), ...
                'MATLAB:validators:mustBeFinite');
        end
    end
    methods
        function verifyAllowed(testCase, schema, item, result)
            % The setting is inside its bounds, blends sum to one, the
            % condition holds and both forms of the setting agree.
            low = item.Bounds(:, 1).';
            high = item.Bounds(:, 2).';
            testCase.verifyGreaterThanOrEqual(result.Coded, low - 1e-12);
            testCase.verifyLessThanOrEqual(result.Coded, high + 1e-12);
            groups = string(item.Groups);
            for group = reshape(unique(groups(groups ~= "")), 1, [])
                testCase.verifyEqual(sum(result.Coded(groups == group)), 1, 'AbsTol', 1e-12);
            end
            if item.Constrained
                testCase.verifyLessThanOrEqual(result.Coded*item.ConditionCoefficients, ...
                    item.ConditionLimit + 1e-11);
            end
            testCase.verifyEqual(height(result.Setting), 1);
            testCase.verifyEqual(codes(schema, result.Setting), result.Coded, 'AbsTol', 1e-12);
        end
    end
end

function result = search(varargin)
    result = patworks.doe.internal.directSearch(varargin{:});
end

function item = named(list, name)
    item = list(string({list.Name}) == name);
    assert(isscalar(item), 'patworks:test:ReferenceCase', 'No reference case %s.', name);
end

function schema = boxOf(names)
    schema = patworks.doe.FactorSchema(names, Bounds=repmat([-1 1], numel(names), 1));
end

function schema = mixtureOf(bounds)
    names = "Part" + string(1:size(bounds, 1));
    schema = patworks.doe.FactorSchema(names, Types=repmat("mixture", 1, numel(names)), ...
        Bounds=bounds);
end

function schema = schemaOf(item)
    % Continuous factors run from 20 to 80 in physical units.
    types = reshape(string(item.Types), 1, []);
    numFactors = numel(types);
    bounds = item.Bounds;
    bounds(types == "continuous", :) = repmat([20 80], nnz(types == "continuous"), 1);
    bounds(types == "categorical", :) = NaN;
    levels = cell(1, numFactors);
    for k = find(types == "categorical")
        levels{k} = "Label" + string(1:item.NumLabels(k));
    end
    schema = patworks.doe.FactorSchema("Factor" + string(1:numFactors), Types=types, ...
        Bounds=bounds, Levels=levels, MixtureGroups=reshape(string(item.Groups), 1, []));
end

function runs = physical(schema, coded)
    runs = schema.decode(array2table(coded, VariableNames=cellstr(schema.Names)));
end

function coded = codes(schema, runs)
    coded = table2array(schema.encode(runs));
end

function value = surfaceValue(item, x)
    value = item.Constant + x*item.Linear + sum((x*item.Quadratic).*x, 2);
    for k = 1:numel(item.LabelFactor)
        chosen = x(:, item.LabelFactor(k)) == item.LabelCode(k);
        value = value + chosen.*(item.LabelConstant(k) + x*item.LabelSlopes(k, :).');
    end
end

function score = limitedScore(item, x)
    % The first response as a share of its range; minus the largest violation
    % when a limit on the second or third is broken.
    values = zeros(size(x, 1), 3);
    for k = 1:3
        values(:, k) = surfaceValue(item.Responses(k), x);
    end
    range = item.ResponseRange.';
    broken = max(max((values(:, 2:3) - item.Limits.')./range(2:3), [], 2), 0);
    score = (values(:, 1) - item.Lowest)/range(1);
    score(broken > 0) = -broken(broken > 0);
end

function constraint = conditionOf(schema, item)
    constraint = [];
    if item.Constrained
        constraint = @(runs) codes(schema, runs)*item.ConditionCoefficients ...
            <= item.ConditionLimit + 1e-12;
    end
end

function points = regionPoints(schema, number)
    % Three-level grid and NUMBER uniform settings of the whole region.
    grid = codes(schema, patworks.doe.internal.candidateGrid(schema, 3, true, 20000));
    stream = RandStream('mt19937ar', 'Seed', 5489);
    numFactors = numel(schema.Names);
    sample = zeros(0, numFactors);
    while size(sample, 1) < number
        uniform = rand(stream, number, numFactors);
        coded = 2*uniform - 1;
        inside = true(number, 1);
        for k = find(schema.Types == "categorical")
            coded(:, k) = min(floor(numel(schema.Levels{k})*uniform(:, k)) + 1, ...
                numel(schema.Levels{k}));
        end
        for group = reshape(unique(schema.MixtureGroups(schema.Types == "mixture")), 1, [])
            members = find(schema.MixtureGroups == group);
            low = schema.Bounds(members, 1).';
            share = -log(uniform(:, members));
            coded(:, members) = low + (1 - sum(low))*share./sum(share, 2);
            inside = inside & all(coded(:, members) <= schema.Bounds(members, 2).', 2);
        end
        sample = [sample; coded(inside, :)]; %#ok<AGROW> two or three batches
    end
    points = [grid; sample(1:number, :)];
end

function value = inCircle(p)
    value = p(:, 1) + p(:, 2);
    value(sum(p.^2, 2) > 0.5) = NaN;
end

function values = counted(tally, values)
    tally('Calls') = tally('Calls') + 1;
    tally('Rows') = tally('Rows') + numel(values);
end

function value = insideOnly(schema, coded)
    runs = physical(schema, coded);
    value = runs.Temperature + 10*runs.pH;
    assert(all(value <= 110 + 1e-9), 'patworks:test:NotAllowed', 'A setting broke the constraint.');
end

function values = column(values, k)
    values = values(:, k);
end

function [schema, model] = exampleModel(example)
    names = ["Temperature", "pH", "Time"];
    schema = patworks.doe.FactorSchema(names, Bounds=example.Bounds);
    runs = array2table(example.Runs, VariableNames=cellstr(names));
    model = patworks.doe.fitResponseSurface(schema, runs, example.Responses, Model="quadratic");
end

function score = limitedYield(model, runs, limit, range, newRun)
    % Yield above 85 as a share of its range; minus the largest violation when
    % a limit is broken. With NEWRUN the range of a new run has to stay inside.
    if newRun
        [predicted, lower, upper] = model.predict(runs, Interval="prediction");
    else
        predicted = model.predict(runs);
        lower = predicted;
        upper = predicted;
    end
    broken = max(max((85 - lower(:, 1))/range(1), (upper(:, 2) - limit)/range(2)), 0);
    score = (predicted(:, 1) - 85)/range(1);
    score(broken > 0) = -broken(broken > 0);
end
