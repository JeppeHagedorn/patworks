classdef DOEBlockedAnalysisTest < matlab.unittest.TestCase
    %DOEBlockedAnalysisTest - Analysis of experiments with blocks and whole plots
    %   Expected values are published, closed forms, or come from
    %   tests/fixtures/doe_blocked_analysis_reference.json (statsmodels; the
    %   generator is in the same folder and names the sources of the data).
    %   DOEAnalysisTest has the tests of the other models and of the notes.

    methods (TestClassSetup)
        function addPackage(testCase)
            tests = fileparts(mfilename('fullpath'));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fileparts(tests)));
        end
    end

    methods (Test)
        function fixedBlockTableMatchesStatsmodels(testCase)
            for name = ["quadratic, three blocks", "dose by catalyst, two blocks"]
                [model, item] = fitBlocked(name);
                numTerms = numel(item.Terms);
                for type = ["Partial", "Sequential"]
                    result = model.analyze(SumOfSquares=lower(type));
                    anova = result.Anova;
                    testCase.verifyEqual(anova.RowType, ["blocks"; "model"; ...
                        repmat("term", numTerms, 1); "residual"; "lack-of-fit"; ...
                        "pure-error"; "total"]);
                    terms = anova(anova.RowType == "term", :);
                    testCase.verifyEqual(terms.Source, string(item.Terms));
                    testCase.verifyEqual(terms.DF, item.Partial.DF);
                    testCase.verifyEqual(terms.DenominatorDF, repmat(item.DFE, numTerms, 1));
                    testCase.verifyEqual(terms.SumSq, item.(type).SumSq, RelTol=1e-7);
                    testCase.verifyEqual(terms.F, item.(type).F, RelTol=1e-7);
                    others = anova(anova.RowType ~= "term", :);
                    testCase.verifyEqual(others.DF, [item.BlocksDF; item.ModelDF; item.DFE; ...
                        item.DFE - item.DFPure; item.DFPure; numel(item.Y) - 1]);
                    testCase.verifyEqual(others.SumSq, [item.BlockSS; item.Model; item.SSE; ...
                        item.SSE - item.PureError; item.PureError; item.Total], RelTol=1e-7);
                    testCase.verifyEqual(others.F(2), (item.Model/item.ModelDF)/ ...
                        (item.SSE/item.DFE), RelTol=1e-7);
                    testCase.verifyEqual([others.F(4) others.pValue(4)], ...
                        [item.LackOfFitF item.LackOfFitP], RelTol=1e-7);
                    testCase.verifyEqual(others.DenominatorDF, [NaN; item.DFE; NaN; ...
                        item.DFPure; NaN; NaN]);
                    testCase.verifyTrue(isnan(others.F(1)) && isnan(others.pValue(1)));
                    for column = ["PRESS", "R2", "AdjustedR2", "PredictedR2", "LackOfFitP"]
                        testCase.verifyEqual(result.Statistics.(column), item.(column), RelTol=1e-7);
                    end
                    testCase.verifyEqual(result.Statistics.DFE, item.DFE);
                end
                terms = model.analyze().Anova;
                testCase.verifyEqual(terms.pValue(terms.RowType == "term"), item.Partial.P, RelTol=1e-7);
            end
            [model, item] = fitBlocked("quadratic, three blocks");
            coefficients = model.analyze().Coefficients;
            testCase.verifyEqual(coefficients.Estimate, item.Coefficients, RelTol=1e-7);
            testCase.verifyEqual(coefficients.StandardError, item.StandardError, RelTol=1e-7);
            testCase.verifyEqual(coefficients.pValue, item.PValue, RelTol=1e-7);
        end

        function lackOfFitUsesRepeatsInAllBlocks(testCase)
            % Pastry dough, 28 runs at 15 settings in 7 days: the settings and
            % the days take 21 degrees of freedom, so 7 are pure error. Only
            % three days repeat a setting, which alone would give 3.
            [schema, runs, item] = pastryDough();
            model = patworks.doe.fitResponseSurface(schema, runs, item.Y, Model="quadratic", ...
                Blocks=item.Blocks);
            result = model.analyze();
            anova = result.Anova;
            lack = anova(anova.RowType == "lack-of-fit", :);
            pure = anova(anova.RowType == "pure-error", :);
            expected = item.Responses;
            testCase.verifyEqual([lack.DF lack.DenominatorDF pure.DF], repmat([5 7 7], 5, 1));
            testCase.verifyEqual(pure.SumSq, [expected.PureError].', RelTol=1e-7);
            testCase.verifyEqual(lack.F, [expected.LackOfFitF].', RelTol=1e-6);
            testCase.verifyEqual(lack.pValue, [expected.LackOfFitP].', RelTol=1e-6);
            % As in the paper only the redness, the fourth response, lacks fit.
            testCase.verifyEqual(find(lack.pValue < .05), 4);
            testCase.verifyTrue(contains(result.Notes(1), "repeated in different blocks count"));

            % Rows add up.
            value = @(type) anova.SumSq(anova.RowType == type);
            testCase.verifyEqual(value("lack-of-fit") + value("pure-error"), value("residual"), ...
                RelTol=1e-10);
            testCase.verifyEqual(value("blocks") + value("model") + value("residual"), ...
                value("total"), RelTol=1e-10);
        end

        function randomDaysMatchThePaper(testCase)
            % Goos and Gilmour (2017), Table 2: variances between days and
            % between runs under the quadratic model, to four decimals.
            [schema, runs, item] = pastryDough();
            model = patworks.doe.fitResponseSurface(schema, runs, item.Y, Model="quadratic", ...
                Blocks=item.Blocks, BlockEffects="random");
            published = [item.Responses.PublishedComponents];
            testCase.verifyEqual(reshape(model.VarianceComponents.Variance, 2, 5), published, ...
                AbsTol=1.1e-4);
            anova = model.analyze().Anova;
            testCase.verifyEqual(height(anova), 45);
            testCase.verifyTrue(all(anova.RowType == "term") && all(isnan(anova.SumSq)));
            testCase.verifyTrue(all(anova.DenominatorDF > 11.99 & anova.DenominatorDF < 18));
        end

        function splitPlotTermsKeepTheirTests(testCase)
            % Stroup's split plot (SAS/STAT 9.3 User's Guide, MIXED, example
            % 58.1) with the runs and the labels in another order.
            item = blockedCase("stroup terms");
            published = [2 6 4.07; 1 9 19.39; 2 9 4.02];
            expected = item.DF_DenominatorDF_F_P;
            schema = patworks.doe.FactorSchema(["A", "B"], Types=["categorical", "categorical"], ...
                Levels={["a3", "a1", "a2"], ["b2", "b1"]});
            order = [13 2 20 7 24 11 5 16 1 22 9 14 3 18 6 23 10 15 4 21 8 17 12 19];
            runs = table("a" + item.WholePlotFactor(order), "b" + item.SubplotFactor(order), ...
                VariableNames=["A", "B"]);
            model = patworks.doe.fitResponseSurface(schema, runs, item.Y(order), ...
                Model="interactions", Blocks="lot " + item.Blocks(order), BlockEffects="random", ...
                WholePlots=categorical(item.WholePlots(order)));
            anova = model.analyze().Anova;
            testCase.verifyEqual(anova.Source, ["A"; "B"; "A:B"]);
            testCase.verifyEqual([anova.DF anova.DenominatorDF anova.F], published, AbsTol=.005);
            testCase.verifyEqual(anova.F, expected(:, 3), RelTol=1e-6);
            testCase.verifyEqual(anova.pValue, expected(:, 4), RelTol=1e-6);
        end

        function repeatsThatOnlyLinkTheBlocks(testCase)
            % One setting in both blocks: its difference is the block effect.
            model = patworks.doe.fitResponseSurface(patworks.doe.FactorSchema("A"), ...
                table([-1; 0; 1; 0], VariableNames="A"), [1; 3; 4; 5], Blocks=[1; 1; 1; 2]);
            result = model.analyze();
            anova = result.Anova;
            testCase.verifyEqual(anova.DF, [1; 1; 1; 1; 1; 0; 3]);
            testCase.verifyEqual(anova.SumSq(anova.RowType == "pure-error"), 0);
            testCase.verifyEqual(anova.SumSq(anova.RowType == "lack-of-fit"), 1/6, RelTol=1e-10);
            testCase.verifyTrue(isnan(anova.F(anova.RowType == "lack-of-fit")));
            testCase.verifyTrue(any(contains(result.Notes, "needed to estimate the block effects")));
        end

        function blockShiftsLeaveNoPureError(testCase)
            % The second block repeats the first, 2 units higher.
            runs = table(repmat([-1; 0; 1], 2, 1), VariableNames="A");
            result = patworks.doe.fitResponseSurface(patworks.doe.FactorSchema("A"), runs, ...
                [1; 3; 4; 3; 5; 6], Blocks=[1; 1; 1; 2; 2; 2]).analyze();
            anova = result.Anova;
            testCase.verifyEqual(anova.DF, [1; 1; 1; 3; 1; 2; 5]);
            testCase.verifyEqual(anova.SumSq, [6; 9; 9; 1/3; 1/3; 0; 46/3], AbsTol=1e-12);
            testCase.verifyTrue(isnan(anova.F(5)));
            testCase.verifyTrue(any(contains(result.Notes, ...
                "identical values of Y1 after the block effects are removed")));
        end
    end
end

function [model, item] = fitBlocked(name)
    item = blockedCase(name);
    if startsWith(name, "quadratic")
        schema = patworks.doe.FactorSchema(["a", "b"]);
        runs = array2table(item.Runs, VariableNames=["a", "b"]);
        form = "quadratic";
    else
        schema = patworks.doe.FactorSchema(["Dose", "Catalyst"], Bounds=[-1 1; NaN NaN], ...
            Types=["continuous", "categorical"], Levels={[], ["A", "B", "C"]});
        runs = table(item.Dose, string(item.Catalyst), VariableNames=["Dose", "Catalyst"]);
        form = "interactions";
    end
    model = patworks.doe.fitResponseSurface(schema, runs, item.Y, Model=form, Blocks=item.Blocks);
end

function [schema, runs, item] = pastryDough()
    names = ["FeedRate", "Moisture", "ScrewSpeed"];
    item = blockedCase("pastry dough");
    schema = patworks.doe.FactorSchema(names);
    runs = array2table(item.Runs, VariableNames=names);
end

function item = blockedCase(name)
    % The cases have different fields, so jsondecode returns a cell array.
    folder = fullfile(fileparts(mfilename('fullpath')), 'fixtures');
    reference = jsondecode(fileread(fullfile(folder, 'doe_blocked_analysis_reference.json')));
    item = reference.cases{cellfun(@(c) strcmp(c.Name, name), reference.cases)};
end
