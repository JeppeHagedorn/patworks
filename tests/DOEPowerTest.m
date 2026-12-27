classdef DOEPowerTest < matlab.unittest.TestCase
    %DOEPowerTest - Power and detectable effect of designed experiments
    %   Expected values are closed forms or come from
    %   tests/fixtures/doe_analysis_reference.json: powers from the noncentral F
    %   distribution of scipy, noncentralities as differences of residual sums
    %   of squares of the true mean in nested statsmodels fits. Those of plans
    %   with blocks are in doe_blocked_analysis_reference.json.

    properties
        Reference % Values of doe_analysis_reference.json
        Designs   % Values of doe_screening_reference.json
        Blocked   % Values of doe_blocked_analysis_reference.json
    end

    methods (TestClassSetup)
        function prepare(testCase)
            tests = fileparts(mfilename('fullpath'));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fileparts(tests)));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(tests));
            folder = fullfile(tests, 'fixtures');
            testCase.Reference = jsondecode(fileread(fullfile(folder, 'doe_analysis_reference.json')));
            testCase.Designs = jsondecode(fileread(fullfile(folder, 'doe_screening_reference.json')));
            testCase.Blocked = jsondecode(fileread(fullfile(folder, 'doe_blocked_analysis_reference.json')));
        end
    end

    methods (Test)
        % --- Noncentral F distribution ----------------------------------------
        function noncentralFMatchesScipy(testCase)
            rows = testCase.Reference.NoncentralF;     % df1, df2, lambda, alpha, F, tail
            testCase.assertSize(rows, [144 6]);
            tail = zeros(144, 1);
            for k = 1:144
                tail(k) = patworks.doe.internal.noncentralFUpperTail( ...
                    rows(k, 5), rows(k, 1), rows(k, 2), rows(k, 3));
            end
            testCase.verifyEqual(tail, rows(:, 6), AbsTol=1e-10);
        end
        function noncentralFLimits(testCase)
            tail = @patworks.doe.internal.noncentralFUpperTail;
            testCase.verifyEqual(tail(3, 2, 9, 0), ...
                patworks.doe.internal.fUpperTail(3, 2, 9), RelTol=1e-12);
            testCase.verifyEqual([tail(0, 2, 9, 5), tail(Inf, 2, 9, 5)], [1 0], AbsTol=1e-13);
            testCase.verifyEqual([tail(NaN, 2, 9, 5), tail(3, 2, 9, NaN)], [NaN NaN]);
            % Above 1e6 the noncentrality no longer counts.
            testCase.verifyEqual(tail(3, 2, 9, Inf), 1, AbsTol=1e-10);
        end

        % --- Factors and labels -----------------------------------------------
        function factorialClosedForm(testCase)
            % Eight runs at +-1: an effect of 2 SD has the noncentrality 8.
            schema = doetest.processSchema();
            plan = patworks.doe.design(schema, Replicates=2);
            result = patworks.doe.designPower(plan);
            testCase.verifyEqual(string(result.Properties.VariableNames), ["Term" "DF" "DFE" ...
                "EffectSize" "Noncentrality" "Power" "DetectableEffect"]);
            testCase.verifySubstring(result.Properties.Description, 'independent runs');
            testCase.verifyEqual(result.Term, ["Temperature"; "pH"]);
            testCase.verifyEqual(result{:, ["DF" "DFE" "EffectSize"]}, [1 5 2; 1 5 2]);
            testCase.verifyEqual(result.Noncentrality, [8; 8], RelTol=1e-12);
            testCase.verifyEqual(result.Power, ...
                repmat(testCase.Reference.Plans.factorialLinear, 2, 1), AbsTol=1e-10);

            plan = patworks.doe.design(schema, Replicates=2, Model="interactions");
            result = patworks.doe.designPower(plan);
            testCase.verifyEqual(result.Term, ["Temperature"; "pH"; "Temperature:pH"]);
            testCase.verifyEqual(result.DFE, [4; 4; 4]);
            testCase.verifyEqual(result.Noncentrality, [8; 8; 8], RelTol=1e-12);
            testCase.verifyEqual(result.Power, ...
                repmat(testCase.Reference.Plans.factorialInteractions, 3, 1), AbsTol=1e-10);
        end
        function detectableEffectReachesTheTarget(testCase)
            plan = patworks.doe.design(doetest.processSchema(), Replicates=2);
            result = patworks.doe.designPower(plan);
            detectable = testCase.Reference.Plans.factorialLinearDetectable;
            testCase.verifyEqual(result.DetectableEffect, [detectable; detectable], RelTol=1e-8);
            % It does not depend on the effect size and returns the target power.
            for target = [0.8 0.95]
                first = patworks.doe.designPower(plan, EffectSize=7, TargetPower=target, ...
                    Alpha=0.01, ResidualSD=0.3);
                second = patworks.doe.designPower(plan, EffectSize=first.DetectableEffect, ...
                    Alpha=0.01, ResidualSD=0.3);
                testCase.verifyEqual(second.Power, [target; target], AbsTol=1e-9);
            end
        end
        function screeningPlans(testCase)
            % Definitive screening design, 6 factors in 17 runs: every column
            % has 14 settings at +-1.
            item = testCase.Designs.Screening(2);
            testCase.assertEqual([item.NumFactors size(item.Runs, 1)], [6 17]);
            result = patworks.doe.designPower(planOf(item.Runs));
            testCase.verifyEqual(result.Term, "X" + (1:6).');
            testCase.verifyEqual(result.DFE, repmat(10, 6, 1));
            testCase.verifyEqual(result.Noncentrality, repmat(14, 6, 1), RelTol=1e-12);
            testCase.verifyEqual(result.Power, ...
                repmat(testCase.Reference.Plans.dsd17Linear, 6, 1), AbsTol=1e-10);

            % Plackett and Burman (1946), 12 runs, first six columns.
            first = double('++-+++---+-' == '+')*2 - 1;
            values = -ones(12, 11);
            for row = 1:11, values(row, :) = circshift(first, row - 1, 2); end
            result = patworks.doe.designPower(planOf(values(:, 1:6)));
            testCase.verifyEqual(result.DFE, repmat(5, 6, 1));
            testCase.verifyEqual(result.Noncentrality, repmat(12, 6, 1), RelTol=1e-12);
            testCase.verifyEqual(result.Power, ...
                repmat(testCase.Reference.Plans.pb12Linear, 6, 1), AbsTol=1e-10);
        end
        function plannedDesignsHaveThePublishedPower(testCase)
            % The same plans as in the other tests, made by design.
            expected = testCase.Reference.Plans;
            schema = patworks.doe.FactorSchema("X" + (1:6));
            result = patworks.doe.designPower(patworks.doe.design(schema, ...
                Family="definitive-screening"));
            testCase.verifyEqual(result.Noncentrality, repmat(14, 6, 1), RelTol=1e-12);
            testCase.verifyEqual(result.Power, repmat(expected.dsd17Linear, 6, 1), AbsTol=1e-10);
            result = patworks.doe.designPower(patworks.doe.design(schema, ...
                Family="plackett-burman", NumRuns=12));
            testCase.verifyEqual(result.Noncentrality, repmat(12, 6, 1), RelTol=1e-12);
            testCase.verifyEqual(result.Power, repmat(expected.pb12Linear, 6, 1), AbsTol=1e-10);
            [names, bounds] = flareRegion(testCase);
            schema = patworks.doe.FactorSchema(names, Types=repmat("mixture", 1, 4), Bounds=bounds);
            plan = patworks.doe.design(schema, Family="mixture", MixturePoints="vertices", ...
                Model="quadratic");
            testCase.assertSize(plan.PhysicalRuns, [27 4]);
            result = patworks.doe.designPower(plan);
            testCase.verifyEqual(result.Power, ...
                [expected.flareMixture; expected.flareMixture2], AbsTol=1e-8);
        end
        function curvatureHasTheSizeOfTheBend(testCase)
            % Levels -1, 0, 1 twice each. The pattern 2*x^2-1 of an effect of
            % 2 SD has the sum of squares 6*4*(2/3)*(1/3) about its mean.
            plan = planOf(repmat([-1; 0; 1], 2, 1), Model="quadratic");
            result = patworks.doe.designPower(plan);
            testCase.verifyEqual(result.Term, ["X1"; "X1^2"]);
            testCase.verifyEqual(result.Noncentrality, [4; 16/3], RelTol=1e-12);
        end
        function cubicTermUsesItsOwnPart(testCase)
            % A raw cubic is mostly a linear effect; 4*x^3-3*x is not.
            values = repmat([-1; -0.5; 0; 0.5; 1], 2, 1);
            result = patworks.doe.designPower(planOf(values, Terms=(0:3).'));
            testCase.verifyEqual(result.Term, ["X1"; "X1^2"; "X1^3"]);
            testCase.verifyEqual(result.Noncentrality(3), 7.2, RelTol=1e-10);
            % Without the lower terms the model has the raw cubic only, whose
            % squares sum to 4*(1+1/64).
            result = patworks.doe.designPower(planOf(values, Terms=[0; 3]));
            testCase.verifyEqual(result.Noncentrality, 4.0625, RelTol=1e-10);
        end
        function threeLabelCategory(testCase)
            schema = patworks.doe.FactorSchema(["Dose" "Catalyst"], ...
                Types=["continuous" "categorical"], Bounds=[-1 1; NaN NaN], ...
                Levels={[-1 0 1], ["A" "B" "C"]});
            plan = patworks.doe.design(schema, Replicates=2, Model="interactions");
            result = patworks.doe.designPower(plan);
            testCase.verifyEqual(result.Term, ["Dose"; "Catalyst"; "Dose:Catalyst"]);
            testCase.verifyEqual(result.DF, [1; 2; 2]);
            testCase.verifyEqual(result.DFE, [12; 12; 12]);
            testCase.verifyEqual(result.Noncentrality, ...
                [12; testCase.Reference.Plans.catalystLambda; 8], RelTol=1e-12);
            testCase.verifyEqual(result.Power(2), testCase.Reference.Plans.catalyst, AbsTol=1e-10);
        end
        function leastFavorablePairOfLabels(testCase)
            % 6, 2 and 2 runs with the labels A, B and C. The pair B-C has 2
            % runs at +1 and 2 at -1 around a mean of 0; for the pair A-B the
            % sum of squares is 8 - 10*(4/10)^2 = 6.4, the same for A-C.
            schema = patworks.doe.FactorSchema("Catalyst", Types="categorical", ...
                Levels={["A" "B" "C"]});
            runs = table(["A"; "A"; "A"; "A"; "A"; "A"; "B"; "B"; "C"; "C"], ...
                VariableNames={'Catalyst'});
            plan = struct('Schema', schema, 'PhysicalRuns', runs, 'Model', "linear", 'Terms', []);
            result = patworks.doe.designPower(plan);
            testCase.verifyEqual(result.Noncentrality, 4, RelTol=1e-12);
        end
        function modelsWithoutLowerTerms(testCase)
            % One indicator of three labels: B against A and C together. The
            % plain indicator has the range 1, and 2 of the 6 runs have the
            % label B: 2^2*6*(1/3)*(2/3) = 16/3.
            schema = patworks.doe.FactorSchema("Catalyst", Types="categorical", ...
                Levels={["A" "B" "C"]});
            runs = table(["A"; "B"; "C"; "A"; "B"; "C"], VariableNames={'Catalyst'});
            plan = struct('Schema', schema, 'PhysicalRuns', runs, 'Model', "linear", ...
                'Terms', [0 0; 1 0]);
            result = patworks.doe.designPower(plan);
            testCase.verifyEqual(result.DF, 1);
            testCase.verifyEqual(result.Noncentrality, 16/3, RelTol=1e-12);

            % Without an intercept the squares are not taken about their mean.
            plan = planOf([-1; 1; 0; -1; 1; 0], Terms=2);
            result = patworks.doe.designPower(plan);
            testCase.verifyEqual(result.DFE, 5);
            testCase.verifyEqual(result.Noncentrality, 16, RelTol=1e-12);
        end

        % --- Mixtures ---------------------------------------------------------
        function mixtureTermsMatchNestedFits(testCase)
            expected = testCase.Reference.Plans;
            [names, bounds, points] = flareRegion(testCase);
            plan = mixturePlan(names, bounds, points, "quadratic");
            result = patworks.doe.designPower(plan);
            testCase.verifyEqual(result.Term, ["mixture"; "mixture^2"]);
            testCase.verifyEqual(result{:, ["DF" "DFE"]}, [3 17; 6 17]);
            testCase.verifyEqual(result.Noncentrality, ...
                [expected.flareMixtureLambda; expected.flareMixture2Lambda], RelTol=1e-7);
            testCase.verifyEqual(result.Power, ...
                [expected.flareMixture; expected.flareMixture2], AbsTol=1e-8);

            % The same runs at two temperatures.
            schema = patworks.doe.FactorSchema(["Temperature" names], ...
                Types=["continuous" repmat("mixture", 1, 4)], Bounds=[20 80; bounds]);
            runs = array2table([repelem([20; 80], 27), [points; points]], ...
                VariableNames=cellstr(schema.Names));
            plan = struct('Schema', schema, 'PhysicalRuns', runs, 'Model', "linear", ...
                'Terms', [zeros(1, 4); eye(4); ones(3, 1) eye(3)]);
            result = patworks.doe.designPower(plan);
            testCase.verifyEqual(result.Term, ["Temperature"; "mixture"; "Temperature:mixture"]);
            testCase.verifyEqual(result.DFE, [46; 46; 46]);
            testCase.verifyEqual(result.Noncentrality(1), 54, RelTol=1e-10);
            testCase.verifyEqual(result.Noncentrality(3), ...
                expected.flareTemperatureMixtureLambda, RelTol=1e-7);
            testCase.verifyEqual(result.Power(3), expected.flareTemperatureMixture, AbsTol=1e-8);
        end
        function powerDoesNotDependOnThePartOrder(testCase)
            [names, bounds, points] = flareRegion(testCase);
            first = patworks.doe.designPower(mixturePlan(names, bounds, points, "quadratic"));
            order = [4 2 1 3];
            second = patworks.doe.designPower(mixturePlan(names(order), bounds(order, :), ...
                points(:, order), "quadratic"));
            testCase.verifyEqual(second.Noncentrality, first.Noncentrality, RelTol=1e-7);
            testCase.verifyEqual(second.Power, first.Power, AbsTol=1e-8);
        end
        function largestBlendingBetweenListedPoints(testCase)
            % In this region the products A*C and B*C bend most on an edge, away
            % from its center. A grid of the region gives the range 0.0436794
            % for both; over vertices and centroids alone it would be 0.0401989
            % and the noncentrality 8.868932.
            bounds = [0.12 0.42; 0.07 0.37; 0.12 0.68];
            points = patworks.doe.internal.mixtureRegion(bounds(:, 1), bounds(:, 2), 2, 1000);
            testCase.assertSize(points, [11 3]);
            plan = mixturePlan(["A" "B" "C"], bounds, [points; points], "quadratic");
            result = patworks.doe.designPower(plan);
            testCase.verifyEqual(result.Term, ["mixture"; "mixture^2"]);
            testCase.verifyEqual(result{:, ["DF" "DFE"]}, [2 16; 3 16]);
            testCase.verifyEqual(result.Noncentrality(2), 7.893968205, RelTol=1e-8);
            testCase.verifyEqual(result.Power(2), 0.532965407, AbsTol=1e-8);
        end
        function binaryBlendIsOneProcessFactor(testCase)
            setting = repmat([-1; 0; 1], 2, 1);
            process = patworks.doe.designPower(planOf(setting, Model="quadratic"));
            blend = patworks.doe.designPower(mixturePlan(["Water" "Oil"], [0.2 0.7; 0.3 0.8], ...
                [0.45 + 0.25*setting, 0.55 - 0.25*setting], "quadratic"));
            testCase.verifyEqual(blend.Term, ["mixture"; "mixture^2"]);
            testCase.verifyEqual(blend{:, 2:7}, process{:, 2:7}, RelTol=1e-9);
        end
        function roundedFractionsKeepEveryPart(testCase)
            % encode accepts a sum within 1e-10 of one. In a region 1e-3 wide
            % such an error must not remove the pattern of the last part.
            [first, second] = ndgrid([0.30 0.301], [0.40 0.401]);
            points = [first(:), second(:), 1 - first(:) - second(:)];
            bounds = [0.30 0.301; 0.40 0.401; 0.298 0.30];
            exact = patworks.doe.designPower(mixturePlan(["A" "B" "C"], bounds, ...
                points, "linear"));
            points(:, 3) = points(:, 3) + [9e-11; -9e-11; 9e-11; 0];
            bounds(3, :) = bounds(3, :) + [-1e-9 1e-9];
            rounded = patworks.doe.designPower(mixturePlan(["A" "B" "C"], bounds, ...
                points, "linear"));
            testCase.verifyEqual(exact.Noncentrality, 2, RelTol=1e-9);
            testCase.verifyEqual(rounded.Noncentrality, exact.Noncentrality, RelTol=1e-5);
        end
        function termsWithoutAPatternGiveNaN(testCase)
            % The vertices of more than 14 parts are not listed.
            schema = patworks.doe.FactorSchema("P" + (1:15), Types=repmat("mixture", 1, 15));
            runs = patworks.doe.internal.candidateGrid(schema, 2, true, 200, "lattice");
            testCase.assertSize(runs, [120 15]);
            plan = struct('Schema', schema, 'PhysicalRuns', [runs; runs], ...
                'Model', "quadratic", 'Terms', []);
            result = patworks.doe.designPower(plan);
            testCase.verifyEqual(result.Term, ["mixture"; "mixture^2"]);
            testCase.verifyEqual(result.DF, [14; 105]);
            testCase.verifyEqual(isnan(result{:, ["Noncentrality" "Power" "DetectableEffect"]}), ...
                [false false false; true true true]);

            % Blending of the third degree has no pattern.
            schema = patworks.doe.FactorSchema(["A" "B" "C"], Types=repmat("mixture", 1, 3));
            runs = patworks.doe.internal.candidateGrid(schema, 3, true, 200, "lattice");
            plan = struct('Schema', schema, 'PhysicalRuns', runs, 'Model', "linear", ...
                'Terms', [0 0; 1 0; 0 1; 1 1; 2 0; 0 2; 2 1]);
            result = patworks.doe.designPower(plan);
            testCase.verifyEqual(result.Term, ["mixture"; "mixture^2"; "mixture^3"]);
            testCase.verifyEqual(isnan(result.Power), [false; false; true]);
            planned = patworks.doe.designPower(plan, Coefficients=[0 0 0 0 0 0 5]);
            testCase.verifyGreaterThan(planned.Power(3), 0.05);
        end

        % --- Options and special plans ----------------------------------------
        function coefficientsGiveTheSamePower(testCase)
            plan = patworks.doe.design(doetest.processSchema(), Replicates=2, ...
                Model="interactions");
            byEffect = patworks.doe.designPower(plan, EffectSize=[2 1 3]);
            result = patworks.doe.designPower(plan, Coefficients=[40 1 -0.5 1.5]);
            testCase.verifyEqual(result.Noncentrality, [8; 2; 18], RelTol=1e-10);
            testCase.verifyEqual(byEffect.Noncentrality, [8; 2; 18], RelTol=1e-10);
            testCase.verifyEqual(result.Power, byEffect.Power, AbsTol=1e-10);
            testCase.verifyEqual(result.EffectSize, NaN(3, 1));
            testCase.verifyEqual(result.DetectableEffect, NaN(3, 1));
            % A term with coefficient zero is found with probability Alpha.
            result = patworks.doe.designPower(plan, Coefficients=[40; 1; 0; 0], Alpha=0.1);
            testCase.verifyEqual(result.Noncentrality(2:3), [0; 0]);
            testCase.verifyEqual(result.Power(2:3), [0.1; 0.1], RelTol=1e-10);
        end
        function resultsScaleWithResidualSD(testCase)
            plan = patworks.doe.design(doetest.processSchema(), Replicates=2);
            unit = patworks.doe.designPower(plan, EffectSize=1.5);
            scaled = patworks.doe.designPower(plan, EffectSize=single(0.75), ResidualSD=0.5);
            testCase.verifyEqual(scaled.Power, unit.Power, AbsTol=1e-12);
            testCase.verifyEqual(scaled.DetectableEffect, 0.5*unit.DetectableEffect, RelTol=1e-12);
            % Without EffectSize it is twice the standard deviation.
            result = patworks.doe.designPower(plan, ResidualSD=0.5);
            testCase.verifyEqual(result.EffectSize, [1; 1]);
        end
        function saturatedPlanGivesNaN(testCase)
            plan = patworks.doe.design(doetest.processSchema(), Model="interactions");
            result = patworks.doe.designPower(plan);
            testCase.verifyEqual(result.DFE, [0; 0; 0]);
            testCase.verifyEqual(result.Noncentrality, [4; 4; 4], RelTol=1e-12);
            testCase.verifyEqual(result{:, ["Power" "DetectableEffect"]}, NaN(3, 2));
        end
        function interceptOnlyModelGivesNoRows(testCase)
            result = patworks.doe.designPower(planOf([-1 0; 1 0; 0 1], Terms=[0 0]));
            testCase.verifySize(result, [0 7]);
        end
        function hugeEffectIsSafe(testCase)
            plan = patworks.doe.design(doetest.processSchema(), Replicates=2);
            for effect = [1e8 1e200]
                result = patworks.doe.designPower(plan, EffectSize=effect);
                testCase.verifyEqual(result.Power, [1; 1], AbsTol=1e-8);
            end
        end
        function unreachableTargetGivesNaN(testCase)
            % One residual degree of freedom and a very strict test.
            plan = patworks.doe.design(doetest.processSchema());
            result = patworks.doe.designPower(plan, Alpha=1e-5);
            testCase.verifyEqual(result.DFE, [1; 1]);
            testCase.verifyEqual(result.DetectableEffect, [NaN; NaN]);
            testCase.verifyLessThan(result.Power, 1e-3);
        end
        function fixedBlocksCostDegreesOfFreedom(testCase)
            % A 2^2 factorial, once in each of two blocks: 8 - 3 - 1 = 4
            % degrees of freedom, and blocks that do not touch the terms.
            schema = doetest.processSchema();
            plan = patworks.doe.design(schema, Replicates=2, ...
                Blocks=repelem(["Monday"; "Tuesday"], 4), BlockEffects="fixed");
            result = testCase.verifyWarningFree(@() patworks.doe.designPower(plan));
            testCase.verifyEqual(result{:, ["DF" "DFE"]}, [1 4; 1 4]);
            testCase.verifyEqual(result.Noncentrality, [8; 8], RelTol=1e-12);
            testCase.verifyEqual(result.Power, repmat(testCase.Blocked.PowerTwoBlocks, 2, 1), ...
                AbsTol=1e-10);
            testCase.verifyEqual(result.Power, repmat(0.5716094577, 2, 1), AbsTol=1e-9);
            testCase.verifySubstring(char(result.Properties.Description), 'inside the fixed blocks');
            planned = patworks.doe.designPower(plan, Coefficients=[40 1 0.5]);
            testCase.verifyEqual(planned.Noncentrality, [8; 2], RelTol=1e-10);

            % The degrees of freedom are those of the table after the runs.
            y = [1; 2; 3; 5; 2; 3; 4; 7];
            model = patworks.doe.fitResponseSurface(schema, plan.PhysicalRuns, y, Blocks=plan.Blocks);
            anova = model.analyze().Anova;
            testCase.verifyEqual(anova.DenominatorDF(anova.RowType == "term"), result.DFE);
        end
        function unevenBlocksLowerTheNoncentrality(testCase)
            % Dose by catalyst, 15 runs in two blocks that share the settings
            % unevenly, so that the block effect overlaps with the terms.
            item = testCase.Blocked.cases{cellfun(@(c) strcmp(c.Name, ...
                'dose by catalyst, two blocks'), testCase.Blocked.cases)};
            schema = patworks.doe.FactorSchema(["Dose" "Catalyst"], ...
                Types=["continuous" "categorical"], Bounds=[-1 1; NaN NaN], ...
                Levels={[], ["A" "B" "C"]});
            runs = table(item.Dose, string(item.Catalyst), VariableNames=["Dose" "Catalyst"]);
            plan = blockedPlan(schema, runs, item.Blocks);
            plan.Model = "interactions";
            result = patworks.doe.designPower(plan);
            testCase.verifyEqual(result.Term, string(item.Terms));
            testCase.verifyEqual(result{:, ["DF" "DFE" "Noncentrality" "Power"]}, ...
                item.Power_DF_DFE_Lambda_Power, RelTol=1e-8);
            % A block effect that equals a term leaves nothing to test.
            plan = blockedPlan(patworks.doe.FactorSchema("A"), ...
                table([-1; -1; 1; 1], VariableNames="A"), [1; 1; 2; 2]);
            testCase.verifyError(@() patworks.doe.designPower(plan), 'patworks:doe:RankDeficient');
        end
        function wholePlotsAndRandomBlocks(testCase)
            % Balanced plans, 4 runs at each level. Temperature is compared
            % between 4 whole plots of 2 runs: the difference of two levels has
            % the variance (1+1/2)*(1/2+1/2) and 4-2 degrees of freedom.
            schema = doetest.processSchema();
            power = @(plan) testCase.verifyWarningFree(@() patworks.doe.designPower(plan));
            plots = {'HardToChange', "Temperature", 'WholePlots', [1; 2; 1; 2; 3; 4; 3; 4]};
            result = power(patworks.doe.design(schema, 'Replicates', 2, plots{:}));
            testCase.verifyEqual(result.DFE, [2; 3], RelTol=1e-10);
            testCase.verifyEqual(result.Noncentrality, [8/3; 8], RelTol=1e-10);
            % scipy.stats.ncf.sf(f.isf(0.05, 1, df), 1, df, lambda)
            testCase.verifyEqual(result.Power, [0.1658093406254668; 0.4900272955079818], RelTol=1e-8);
            testCase.verifySubstring(char(result.Properties.Description), 'Kenward-Roger');
            % Complete blocks: both factors are compared inside the blocks, so
            % random blocks give the power of fixed ones.
            blocks = {'Replicates', 2, 'Blocks', repelem([1; 2], 4), 'BlockEffects'};
            result = power(patworks.doe.design(schema, blocks{:}, "random"));
            fixed = power(patworks.doe.design(schema, blocks{:}, "fixed"));
            testCase.verifyEqual(result.DFE, [4; 4], RelTol=1e-10);
            testCase.verifyEqual(result{:, 2:end}, fixed{:, 2:end}, RelTol=1e-8);
            % Two whole plots in each of two random blocks leave one degree of
            % freedom between them.
            result = power(patworks.doe.design(schema, blocks{:}, "random", plots{:}));
            testCase.verifyEqual(result.DFE, [1; 3], RelTol=1e-10);
            testCase.verifyEqual(result.Noncentrality, [8/3; 8], RelTol=1e-10);
        end
        function wrongInputsAreRefused(testCase)
            plan = patworks.doe.design(doetest.processSchema(), Replicates=2);
            power = @(varargin) patworks.doe.designPower(plan, varargin{:});
            testCase.verifyError(@() power('EffectSize', 1, 'Coefficients', [1 1 1]), ...
                'patworks:doe:EffectSize');
            testCase.verifyError(@() power('EffectSize', [1 2 3]), 'patworks:doe:EffectSize');
            testCase.verifyError(@() power('Coefficients', [1 1]), 'patworks:doe:EffectSize');
            testCase.verifyError(@() power('TargetPower', 0.05), 'patworks:doe:TargetPower');
            testCase.verifyError(@() power('TargetPower', 0.2, 'Alpha', 0.3), ...
                'patworks:doe:TargetPower');
            testCase.verifyError(@() power('ResidualSD', 0), 'MATLAB:validators:mustBePositive');
            testCase.verifyError(@() power('EffectSize', -1), 'MATLAB:validators:mustBePositive');
            testCase.verifyError(@() patworks.doe.designPower(planOf([-1 -1; 1 1; 0 0])), ...
                'patworks:doe:RankDeficient');
        end
        function dependentRunsAreReported(testCase)
            plan = patworks.doe.design(doetest.processSchema(), Replicates=2);
            expected = testCase.verifyWarningFree(@() patworks.doe.designPower(plan));
            hard = plan; hard.Provenance.HardToChange = "Temperature";
            result = testCase.verifyWarning(@() patworks.doe.designPower(hard), ...
                'patworks:doe:PowerAssumption');
            testCase.verifyEqual(result.Power, expected.Power, AbsTol=1e-12);
            blocked = plan; blocked.Blocks = repelem(["a"; "b"], 4);
            testCase.verifyWarning(@() patworks.doe.designPower(blocked), ...
                'patworks:doe:PowerAssumption');
        end
    end

    methods (Access = private)
        function [names, bounds, points] = flareRegion(testCase)
            % All 27 vertices and centroids of the region of McLean and
            % Anderson (1966).
            names = ["Magnesium" "Nitrate" "Strontium" "Binder"];
            item = testCase.Designs.Mixture(3);
            bounds = item.Bounds; points = item.Points;
            testCase.assertEqual(string(item.Name), "flare");
            testCase.assertSize(points, [27 4]);
        end
    end
end

function plan = planOf(values, options)
    % The fields designPower needs, for factors X1, X2, ... on the coded scale.
    arguments
        values
        options.Model = "linear"
        options.Terms = []
    end
    names = "X" + (1:size(values, 2));
    plan = struct('Schema', patworks.doe.FactorSchema(names), ...
        'PhysicalRuns', array2table(values, VariableNames=cellstr(names)), ...
        'Model', options.Model, 'Terms', options.Terms);
end

function plan = blockedPlan(schema, runs, blocks)
    % A plan with fixed block effects for given runs.
    plan = struct('Schema', schema, 'PhysicalRuns', runs, 'Model', "linear", 'Terms', [], ...
        'Blocks', blocks, 'WholePlots', [], 'ErrorStructure', struct('Structured', true, ...
        'WholePlotVarianceRatio', 0, 'BlockEffects', "fixed", 'BlockVarianceRatio', 0));
end

function plan = mixturePlan(names, bounds, points, model)
    schema = patworks.doe.FactorSchema(names, Types=repmat("mixture", 1, numel(names)), ...
        Bounds=bounds);
    plan = struct('Schema', schema, ...
        'PhysicalRuns', array2table(points, VariableNames=cellstr(names)), ...
        'Model', model, 'Terms', []);
end
