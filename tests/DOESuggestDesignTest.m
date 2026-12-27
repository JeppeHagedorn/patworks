classdef DOESuggestDesignTest < matlab.unittest.TestCase
    %DOESuggestDesignTest - Check the suggested family, model and number of runs
    %   The expected numbers follow from the rule in the help of suggestDesign:
    %   (number of model terms) + min(7, factors + 4) for a searched plan, and
    %   the size of the table for the other families.
    properties (TestParameter)
        Goal = {"screen", "predict", "optimize"}
        % factorSet inputs: continuous factors, labels per category, parts
        Factors = struct('one', {{1}}, 'three', {{3}}, 'six', {{6}}, 'twoLabels', {{0, [2 2 2]}}, ...
            'threeLabels', {{2, 3}}, 'mixture', {{0, [], 3}})
        Usable = usableCases()
        Least = struct( ...
            'oneFactor', {{1, {}, 5}}, 'twoFactors', {{2, {}, 8}}, ...
            'threeFactors', {{3, {}, 12}}, 'fourFactors', {{4, {}, 17}}, ...
            'noCenter', {{3, {'CenterPoints', 0}, 10}}, ...
            'twoReplicates', {{2, {'CenterPoints', 0, 'Replicates', 2}, 12}}, ...
            'twoBlocks', {{3, {'NumBlocks', 2}, 11}}, ...
            'threeBlocks', {{3, {'NumBlocks', 3}, 12}}, ...
            'randomBlocks', {{3, {'NumBlocks', 3, 'BlockEffects', "random"}, 10}}, ...
            'groups', {{3, {'HardToChange', "C1"}, 10}})
    end
    methods (TestClassSetup)
        function addProject(testCase)
            folder = fileparts(mfilename('fullpath'));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fileparts(folder)));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(folder));
        end
    end
    methods (Test)
        % --- The rule -------------------------------------------------------
        function ruleTable(testCase)
            best = "i-optimal"; d = "d-optimal"; full = "full-factorial"; dsd = "definitive-screening";
            q = "quadratic"; s = "purequadratic"; x = "interactions"; lin = "linear";
            % factors, goal, other options, family, model, runs, center runs, replicates
            rows = { ...
                {1}, "predict", {}, best, q, 8, 3, 1
                {2}, "predict", {}, best, q, 12, 3, 1
                {3}, "predict", {}, best, q, 17, 3, 1
                {4}, "predict", {}, best, q, 22, 3, 1
                {5}, "predict", {}, best, q, 28, 3, 1
                {6}, "predict", {}, best, q, 35, 3, 1
                {9}, "predict", {}, best, q, 62, 3, 1
                {10}, "predict", {}, dsd, s, 25, 0, 1
                {3}, "optimize", {}, best, q, 17, 3, 1
                {5}, "optimize", {}, best, q, 28, 3, 1
                {6}, "optimize", {}, dsd, s, 17, 0, 1
                {9}, "optimize", {}, dsd, s, 25, 0, 1
                {6}, "optimize", {'Model', q}, best, q, 35, 3, 1
                {6}, "optimize", {'NumRuns', 29}, d, s, 29, 3, 1
                {6}, "optimize", {'NumRuns', 30}, best, q, 30, 3, 1
                {6}, "optimize", {'NumRuns', 40}, best, q, 40, 3, 1
                {4}, "predict", {'MaxCandidates', 80}, dsd, s, 13, 0, 1
                {3}, "optimize", {'MaxCandidates', 20}, full, x, 11, 3, 1
                {1}, "screen", {}, best, q, 8, 3, 1
                {2}, "screen", {}, full, x, 7, 3, 1
                {3}, "screen", {}, full, x, 11, 3, 1
                {4}, "screen", {}, dsd, s, 13, 0, 1
                {5}, "screen", {}, dsd, s, 17, 0, 1
                {8}, "screen", {}, dsd, s, 21, 0, 1
                {4}, "screen", {'Model', lin}, dsd, lin, 13, 0, 1
                {4}, "screen", {'Model', q}, d, q, 22, 3, 1
                {3}, "screen", {'NumRuns', 20}, d, x, 20, 3, 1
                {4}, "screen", {'NumRuns', 20}, d, s, 20, 3, 1
                {0, [2 2]}, "screen", {}, full, x, 8, 0, 2
                {0, [2 2 2]}, "screen", {}, full, x, 16, 0, 2
                {0, [2 2 2 2 2 2 2]}, "screen", {}, "plackett-burman", lin, 12, 0, 1
                {2, 3}, "predict", {}, best, q, 19, 0, 1
                {2, 3}, "screen", {}, d, lin, 12, 0, 1
                {0, [], 3}, "predict", {}, best, q, 13, 3, 1
                {0, [], 3}, "screen", {}, d, lin, 10, 3, 1};
            for k = 1:size(rows, 1)
                [factors, goal, more, family, model, runs, centers, replicates] = rows{k, :};
                suggestion = patworks.doe.suggestDesign(factorSet(factors{:}), more{:}, Goal=goal);
                label = "Row " + k;
                testCase.verifyEqual(suggestion.Family, family, label);
                testCase.verifyEqual(suggestion.Model, model, label);
                testCase.verifyEqual(suggestion.NumRuns, runs, label);
                testCase.verifyEqual(suggestion.Goal, goal, label);
                testCase.verifyEqual([suggestion.Options.CenterPoints suggestion.Options.Replicates], ...
                    [centers replicates], label);
            end
        end
        function blocksAndGroups(testCase)
            schema = factorSet(3);
            suggest = @(varargin) patworks.doe.suggestDesign(schema, varargin{:});
            sizes = @(s) accumarray(s.Options.Blocks, 1).';
            one = suggest('NumBlocks', 2);
            testCase.verifyEqual([one.NumRuns one.Options.CenterPoints], [18 0]);
            testCase.verifyEqual(sizes(one), [9 9]);
            testCase.verifyEqual(one.Options.BlockEffects, "fixed");
            one = suggest('NumBlocks', 3, 'BlockEffects', "random");
            testCase.verifyEqual(one.NumRuns, 19);
            testCase.verifyEqual(sizes(one), [7 6 6]);
            testCase.verifyEqual(one.Options.BlockEffects, "random");
            one = suggest('HardToChange', "C1");
            testCase.verifyEqual([one.NumRuns one.Options.NumWholePlots], [21 7]);
            testCase.verifyEqual(one.Options.HardToChange, "C1");
            testCase.verifyFalse(isfield(one.Options, 'Blocks'));
            one = suggest('HardToChange', "C1", 'Goal', "screen");
            testCase.verifyEqual({one.Family, one.Model}, {"d-optimal", "linear"});
            testCase.verifyEqual([one.NumRuns one.Options.NumWholePlots], [12 6]);
            one = suggest('HardToChange', "C1", 'NumBlocks', 2);
            testCase.verifyEqual([one.NumRuns one.Options.NumWholePlots], [24 8]);
            % With few runs there are fewer groups, so that each has two runs.
            one = suggest('HardToChange', "C1", 'NumRuns', 12);
            testCase.verifyEqual(one.Options.NumWholePlots, 6);
            one = suggest('HardToChange', "C1", 'NumWholePlots', 5);
            testCase.verifyEqual([one.NumRuns one.Options.NumWholePlots], [20 5]);
        end
        function everyQuestionWithEveryModel(testCase, Goal, Factors)
            schema = factorSet(Factors{:});
            for model = ["", "linear", "interactions", "quadratic", "purequadratic"]
                suggestion = patworks.doe.suggestDesign(schema, Goal=Goal, Model=model);
                if model ~= ""
                    testCase.verifyEqual(suggestion.Model, model);
                end
                testCase.verifyGreaterThanOrEqual(suggestion.NumRuns, suggestion.LeastRuns);
                testCase.verifyGreaterThanOrEqual(suggestion.LeastRuns, suggestion.NumTerms);
                testCase.verifyClass(suggestion.Reason, 'string');
                testCase.verifyTrue(endsWith(suggestion.Reason, "."));
                settings = namedargs2cell(suggestion.Options);
                plan = patworks.doe.design(schema, settings{:}, NumStarts=1);
                testCase.verifyTrue(plan.Diagnostics.IsFullRank);
                testCase.verifyEqual(plan.Diagnostics.NumTerms, suggestion.NumTerms);
            end
        end
        function suggestedPlanIsUsable(testCase, Usable)
            [factors, more] = Usable{:};
            schema = factorSet(factors{:});
            suggestion = patworks.doe.suggestDesign(schema, more{:});
            settings = namedargs2cell(suggestion.Options);
            plan = patworks.doe.design(schema, settings{:}, Seed=1);
            testCase.verifyEqual(plan.Provenance.Family, suggestion.Family);
            testCase.verifyEqual(height(plan.PhysicalRuns), suggestion.NumRuns);
            testCase.verifyTrue(plan.Diagnostics.IsFullRank);
            testCase.verifyGreaterThanOrEqual(plan.Diagnostics.ResidualDegreesOfFreedom, 3);
            if isfield(suggestion.Options, 'ConstraintFcn')
                testCase.verifyTrue(all(plan.PhysicalRuns.C1 + plan.PhysicalRuns.C2 <= 0.5 + 1e-9));
            end
        end

        % --- What the user gives --------------------------------------------
        function givenValuesAreKept(testCase)
            suggestion = patworks.doe.suggestDesign(factorSet(3), Family="d-optimal", Model="linear", ...
                NumRuns=14, CenterPoints=2, Replicates=2, MaxCandidates=1000);
            testCase.verifyEqual(suggestion.Options, struct('Family', "d-optimal", 'Model', "linear", ...
                'MaxCandidates', 1000, 'AvoidDuplicates', false, 'NumStarts', 10, 'NumRuns', 14, ...
                'CenterPoints', 2, 'Replicates', 2));
            testCase.verifyEqual(suggestion.Goal, "predict");
            suggestion = patworks.doe.suggestDesign(factorSet(5), Family="plackett-burman", NumRuns=24);
            testCase.verifyEqual([suggestion.NumRuns suggestion.LeastRuns suggestion.Options.NumRuns], ...
                [24 8 24]);
            suggestion = patworks.doe.suggestDesign(factorSet(4), Family="fractional-factorial", ...
                Generators="a b c abc", CenterPoints=0);
            testCase.verifyEqual(suggestion.Options.Generators, "a b c abc");
            testCase.verifyEqual([suggestion.NumRuns suggestion.LeastRuns suggestion.Options.Replicates], ...
                [8 8 1]);
        end
        function leastRunsAreLeast(testCase, Least)
            [numFactors, more, least] = Least{:};
            schema = factorSet(numFactors);
            suggest = @(n) patworks.doe.suggestDesign(schema, more{:}, ...
                Family="d-optimal", Model="quadratic", NumRuns=n);
            suggestion = suggest(least);
            testCase.verifyEqual(suggestion.LeastRuns, least);
            settings = namedargs2cell(suggestion.Options);
            plan = patworks.doe.design(schema, settings{:});
            testCase.verifyTrue(plan.Diagnostics.IsFullRank);
            testCase.verifyError(@() suggest(least - 1), 'patworks:doe:RunBudget');
        end
        function standardFractionsHaveTheirResolution(testCase)
            resolution = zeros(1, 9); runs = zeros(1, 9);
            for p = 3:11
                suggestion = patworks.doe.suggestDesign(factorSet(p), Family="fractional-factorial", ...
                    CenterPoints=0, Replicates=1);
                settings = namedargs2cell(suggestion.Options);
                plan = patworks.doe.design(factorSet(p), settings{:});
                resolution(p-2) = plan.Provenance.Resolution;
                runs(p-2) = height(plan.PhysicalRuns);
                testCase.verifyTrue(plan.Diagnostics.IsFullRank);
            end
            testCase.verifyEqual(resolution, [3 4 5 4 4 4 4 4 4]);
            testCase.verifyEqual(runs, [4 8 16 16 16 16 32 32 32]);
            for p = [2 12]
                testCase.verifyError(@() patworks.doe.suggestDesign(factorSet(p), ...
                    Family="fractional-factorial"), 'patworks:doe:NoSuggestion');
            end
        end
        function listedLevels(testCase)
            schema = patworks.doe.FactorSchema(["A", "B", "C"], Levels={[-1 1], [], []});
            suggestion = patworks.doe.suggestDesign(schema);
            testCase.verifyEqual([suggestion.NumRuns suggestion.NumTerms], [16 9]);
            testCase.verifySize(suggestion.Options.Terms, [9 3]);
            testCase.verifyFalse(any(suggestion.Options.Terms(:, 1) > 1));
            testCase.verifySubstring(suggestion.Reason, "A has two settings only");
            settings = namedargs2cell(suggestion.Options);
            plan = patworks.doe.design(schema, settings{:}, NumStarts=1);
            testCase.verifyTrue(plan.Diagnostics.IsFullRank);
            % Two settings leave out the middle, and so do these three.
            schema = patworks.doe.FactorSchema(["A", "B", "C", "D"], Levels={[-1 0.2 1], [], [], []});
            [suggestion, families] = patworks.doe.suggestDesign(schema, Goal="screen");
            testCase.verifyEqual(suggestion.Family, "d-optimal");
            testCase.verifyEqual(suggestion.Options.CenterPoints, 0);
            barred = families(ismember(families.Family, ...
                ["central-composite", "definitive-screening", "box-behnken"]), :);
            testCase.verifyFalse(any(barred.Available));
            testCase.verifyTrue(all(contains(barred.Reason, "listed settings of A")));
            testCase.verifyError(@() patworks.doe.suggestDesign(schema, CenterPoints=3), ...
                'patworks:doe:NoSuggestion');
            schema = patworks.doe.FactorSchema(["A", "B"], Levels={0, []});
            testCase.verifyError(@() patworks.doe.suggestDesign(schema), 'patworks:doe:NoSuggestion');
        end
        function longListsOfLevelsAreScreenedFirst(testCase)
            % 11^5 combinations of settings are too many to choose from.
            schema = patworks.doe.FactorSchema("C" + (1:5), Levels=repmat({(-5:5)/5}, 1, 5));
            suggestion = patworks.doe.suggestDesign(schema);
            testCase.verifyEqual(suggestion.Family, "definitive-screening");
            testCase.verifyEqual(suggestion.NumRuns, 17);
            testCase.verifySubstring(suggestion.Reason, "more than 50000 combinations");
            testCase.verifyError(@() patworks.doe.suggestDesign(schema, Model="quadratic"), ...
                'patworks:doe:NoSuggestion');
        end
        function screeningFirstNamesTheRuns(testCase)
            suggestion = patworks.doe.suggestDesign(factorSet(6), Goal="optimize");
            testCase.verifySubstring(suggestion.Reason, "needs at least 30 runs");
            suggestion = patworks.doe.suggestDesign(factorSet(6), Goal="optimize", NumRuns=30);
            testCase.verifyEqual(suggestion.LeastRuns, 30);
            testCase.verifyFalse(contains(suggestion.Reason, "Screen first"));
        end
        function centerOutsideTheConstraint(testCase)
            schema = factorSet(2);
            limit = @(runs) abs(runs.C1) + abs(runs.C2) >= 0.5;      % only the middle is out
            suggestion = patworks.doe.suggestDesign(schema, ConstraintFcn=limit);
            testCase.verifyEqual(suggestion.Options.CenterPoints, 0);
            testCase.verifyEqual(suggestion.Options.ConstraintFcn, limit);
            testCase.verifyError(@() patworks.doe.suggestDesign(schema, ConstraintFcn=limit, ...
                CenterPoints=1), 'patworks:doe:NoSuggestion');
        end

        % --- All families ---------------------------------------------------
        function familiesAgreeWithTheirPlans(testCase)
            schema = factorSet(3);
            before = rng();
            [~, families] = patworks.doe.suggestDesign(schema);
            testCase.verifyEqual(rng(), before);
            testCase.verifyEqual(families.Properties.VariableNames, ...
                {'Family', 'Available', 'Model', 'LeastRuns', 'SuggestedRuns', 'Reason'});
            testCase.verifyEqual(families.Family(~families.Available), "mixture");
            rows = families(families.Available, :);
            testCase.verifyEqual(rows.Family, ["full-factorial"; "fractional-factorial"; ...
                "plackett-burman"; "definitive-screening"; "central-composite"; "box-behnken"; ...
                "latin-hypercube"; "d-optimal"; "i-optimal"]);
            testCase.verifyEqual(rows.LeastRuns, [8; 4; 8; 13; 14; 13; 10; 12; 12]);
            testCase.verifyEqual(rows.SuggestedRuns, [11; 7; 8; 13; 17; 15; 17; 17; 17]);
            for k = 1:height(rows)
                suggestion = patworks.doe.suggestDesign(schema, Family=rows.Family(k));
                testCase.verifyEqual(suggestion.NumRuns, rows.SuggestedRuns(k));
                testCase.verifyEqual(suggestion.Model, rows.Model(k));
                settings = namedargs2cell(suggestion.Options);
                plan = patworks.doe.design(schema, settings{:}, Seed=1);
                testCase.verifyEqual(height(plan.PhysicalRuns), rows.SuggestedRuns(k));
                testCase.verifyTrue(plan.Diagnostics.IsFullRank);
            end
        end
        function unavailableFamiliesSayWhy(testCase)
            [~, families] = patworks.doe.suggestDesign(factorSet(2, 3));
            testCase.verifyEqual(families.Family(families.Available), ...
                ["full-factorial"; "d-optimal"; "i-optimal"]);
            barred = families(~families.Available, :);
            testCase.verifyTrue(all(isnan([barred.LeastRuns barred.SuggestedRuns]), 'all'));
            testCase.verifyTrue(all(strlength(families.Reason) > 0));
            [~, families] = patworks.doe.suggestDesign(factorSet(3), NumBlocks=2);
            testCase.verifyEqual(families.Family(families.Available), ["d-optimal"; "i-optimal"]);
        end
        function noSuggestionErrors(testCase)
            refuse = @(factors, reason, varargin) testCase.verifyError( ...
                @() patworks.doe.suggestDesign(factorSet(factors), varargin{:}), "patworks:doe:" + reason);
            refuse(49, "NoSuggestion", 'Goal', "screen");
            refuse(3, "NoSuggestion", 'NumBlocks', 5, 'CenterPoints', 3, 'NumRuns', 17);
            refuse(3, "NoSuggestion", 'NumBlocks', 2, 'Replicates', 2);
            refuse(3, "NoSuggestion", 'HardToChange', "C1", 'CenterPoints', 2);
            refuse(3, "NoSuggestion", 'NumBlocks', 2, 'Family', "box-behnken");
            refuse(3, "NoSuggestion", 'Family', "box-behnken", 'CenterPoints', 0);
            refuse(4, "NoSuggestion", 'Family', "definitive-screening", 'Model', "quadratic");
            refuse(3, "NoSuggestion", 'Family', "mixture");
            refuse(3, "NoSuggestion", 'ConstraintFcn', @(runs) false(height(runs), 1));
            refuse(2, "RunBudget", 'Family', "central-composite", 'NumRuns', 20);
            refuse(5, "RunBudget", 'Family', "plackett-burman", 'NumRuns', 13);
            refuse(3, "RunBudget", 'NumRuns', 18, 'Replicates', 2, 'Model', "linear");
            refuse(3, "RunBudget", 'NumRuns', 9, 'HardToChange', "C1");
            refuse(3, "WholePlots", 'NumWholePlots', 4);
            refuse(3, "WholePlots", 'NumWholePlots', 2, 'HardToChange', "C1");
            refuse(3, "HardToChange", 'HardToChange', "pH");
            refuse(3, "Constraint", 'ConstraintFcn', 1);
            refuse(4, "Generators", 'Family', "fractional-factorial", 'Generators', "a b ab");
        end
        function runBudgetNamesTheNumbers(testCase)
            message = "";
            try
                patworks.doe.suggestDesign(factorSet(3), NumRuns=11);
            catch problem
                message = string(problem.message);
            end
            testCase.verifyEqual(message, "A quadratic model in 3 factors has 10 terms; " + ...
                "with 3 center runs the plan needs at least 12 runs.");
        end
        function limitThatLeavesTooFewSettingsNamesTheFactor(testCase)
            % A plan chooses among the low end, the middle and the high end.
            names = ["Temperature", "Time"]; bounds = [40 80; 10 60];
            schema = patworks.doe.FactorSchema(names, Bounds=bounds);
            low = @(runs) runs.Temperature <= 70;
            testCase.verifyEqual(refusal(schema, ConstraintFcn=low), ...
                "The limits leave only 2 settings of Temperature to choose from (40 and 60); a quadratic " + ...
                "model needs 3. Set the range of Temperature to the allowed part instead, or choose a " + ...
                "model without squares.");
            testCase.verifyEqual(refusal(schema, ConstraintFcn=@(runs) runs.Time > 50, Model="linear"), ...
                "The limits leave only 1 setting of Time to choose from (60); a linear model needs 2. " + ...
                "Set the range of Time to the allowed part instead.");
            listed = patworks.doe.FactorSchema(names, Bounds=bounds, Levels={[40 50 80], []});
            testCase.verifySubstring(refusal(listed, ConstraintFcn=low), ...
                "(40 and 50); a quadratic model needs 3. List other settings of Temperature, or");

            % What the message proposes works.
            suggestion = patworks.doe.suggestDesign(schema, ConstraintFcn=low, Model="interactions");
            testCase.verifyEqual(suggestion.NumTerms, 4);
            schema = patworks.doe.FactorSchema(names, Bounds=[40 70; 10 60]);
            testCase.verifyEqual(patworks.doe.suggestDesign(schema, ConstraintFcn=low).NumTerms, 6);
        end
    end
end

function message = refusal(schema, varargin)
    % The message of the error that suggestDesign raises ("" for none).
    message = "";
    try
        patworks.doe.suggestDesign(schema, varargin{:});
    catch problem
        message = string(problem.message);
    end
end

function schema = factorSet(numContinuous, labels, numParts)
    % Continuous factors C1.., categories K1.. with LABELS(k) labels, parts M1..
    arguments
        numContinuous
        labels = []
        numParts = 0
    end
    numCategories = numel(labels);
    names = ["C" + (1:numContinuous), "K" + (1:numCategories), "M" + (1:numParts)];
    types = [repmat("continuous", 1, numContinuous), repmat("categorical", 1, numCategories), ...
        repmat("mixture", 1, numParts)];
    levels = cell(1, numel(names));
    for k = 1:numCategories
        levels{numContinuous + k} = "L" + (1:labels(k));
    end
    schema = patworks.doe.FactorSchema(names, Types=types, Levels=levels);
end

function cases = usableCases()
    % Factors and options of the plans that are built in full.
    limit = @(runs) runs.C1 + runs.C2 <= 0.5;
    cases = struct( ...
        'predict', {{{3}, {}}}, ...
        'screenThree', {{{3}, {'Goal', "screen"}}}, ...
        'screenSix', {{{6}, {'Goal', "screen"}}}, ...
        'screenTwoLabels', {{{0, [2 2]}, {'Goal', "screen"}}}, ...
        'screenSevenCategories', {{{0, [2 2 2 2 2 2 2]}, {'Goal', "screen"}}}, ...
        'category', {{{2, 3}, {}}}, ...
        'mixture', {{{0, [], 3}, {}}}, ...
        'mixtureFamily', {{{0, [], 3}, {'Family', "mixture"}}}, ...
        'twoBlocks', {{{3}, {'NumBlocks', 2}}}, ...
        'fiveBlocks', {{{3}, {'NumBlocks', 5}}}, ...
        'randomBlocks', {{{3}, {'NumBlocks', 3, 'BlockEffects', "random"}}}, ...
        'blockWithCenterRuns', {{{3}, {'NumBlocks', 2, 'CenterPoints', 3}}}, ...
        'groups', {{{3}, {'HardToChange', "C1"}}}, ...
        'groupsInBlocks', {{{3}, {'HardToChange', "C1", 'NumBlocks', 2}}}, ...
        'constraint', {{{3}, {'ConstraintFcn', limit}}}, ...
        'constraintOnComposite', {{{4}, {'ConstraintFcn', limit, 'Family', "central-composite"}}}, ...
        'latinHypercube', {{{3}, {'Family', "latin-hypercube"}}});
end
