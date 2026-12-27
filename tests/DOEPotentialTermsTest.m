classdef DOEPotentialTermsTest < matlab.unittest.TestCase
    %DOEPotentialTermsTest - Check D-optimal plans with terms that are only possible
    %   The criterion of DuMouchel and Jones (1994) is compared with a known
    %   optimum (enumerated), with closed forms, and with the information matrix
    %   that the test builds from its definition. The plans that must not
    %   depend on an order are compared with each other.
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(mfilename('fullpath'))));
        end
    end
    methods (Test)
        % --- The search -----------------------------------------------------
        function halfFractionIsTheOptimum(testCase)
            % Four factors in eight runs. Of all multisets of eight corners the
            % resolution IV half fraction is best: det = 8^5*5^3 = 4096000.
            for levels = {{}, repmat({[-1 1]}, 1, 4)}
                schema = patworks.doe.FactorSchema("X" + (1:4), Levels=levels{1});
                for seed = 1:3
                    plan = testCase.verifyWarningFree(@() patworks.doe.design(schema, ...
                        Family="d-optimal", NumRuns=8, PotentialTerms="interactions", Seed=seed));
                    testCase.verifyEqual(plan.Provenance.Search.CriterionValue, log(4096000), AbsTol=1e-9);
                    products = prod(plan.CodedRuns{:, :}, 2);
                    testCase.verifyEqual(products, repmat(products(1), 8, 1), AbsTol=1e-12);
                    testCase.verifyEqual(abs(products(1)), 1, AbsTol=1e-12);
                    testCase.verifyEqual(plan.Diagnostics.LogDetInformation, 5*log(8), AbsTol=1e-10);
                end
            end
            testCase.verifyEqual(plan.Provenance.Engine, "native:modified-fedorov:bayesian");
            testCase.verifyEqual(plan.Diagnostics.NumTerms, 5);
            testCase.verifyEqual(plan.PotentialTerms.PriorSD, 1);
            testCase.verifyEqual(plan.PotentialTerms.TermNames, ...
                ["X1:X2" "X1:X3" "X1:X4" "X2:X3" "X2:X4" "X3:X4"]);
            aliases = patworks.doe.aliasMatrix(plan, Omitted="potential");
            testCase.verifyEqual(aliases{:, :}, zeros(5, 6));
        end
        function priorEntersTheCriterion(testCase)
            % Each pair of aliased interactions gives the block
            % [2+1/s^2 2; 2 2+1/s^2], in either half fraction.
            schema = patworks.doe.FactorSchema("X" + (1:4));
            for priorSD = [0.5 2 5]
                plan = patworks.doe.design(schema, Family="d-optimal", NumRuns=8, ...
                    PotentialTerms="interactions", PriorSD=priorSD, Seed=1);
                testCase.verifyEqual(plan.Provenance.Search.CriterionValue, ...
                    5*log(8) + 3*log((2 + 1/priorSD^2)^2 - 4), AbsTol=1e-9);
                testCase.verifyEqual(plan.PotentialTerms.PriorSD, priorSD);
            end
        end
        function mainEffectsBecomeClearOfInteractions(testCase)
            % Six factors in twelve runs, fewer runs than the 22 terms.
            schema = patworks.doe.FactorSchema("X" + (1:6));
            call = @(varargin) patworks.doe.design(schema, 'Family', "d-optimal", ...
                'NumRuns', 12, 'Seed', 1, varargin{:});
            plain = call(); plan = call('PotentialTerms', "interactions");
            unbiased = patworks.doe.aliasMatrix(plan); biased = patworks.doe.aliasMatrix(plain);
            testCase.verifyEqual(unbiased{2:end, :}, zeros(6, 15));
            testCase.verifyGreaterThan(sqrt(mean(biased{2:end, :}.^2, 'all')), 0.25);
            % What this costs: 8 % of the D-efficiency.
            testCase.verifyGreaterThan(plan.Diagnostics.DEfficiency, 0.9*plain.Diagnostics.DEfficiency);
            testCase.verifyLessThan(plan.Diagnostics.DEfficiency, plain.Diagnostics.DEfficiency);
            testCase.verifyEqual(plan.Diagnostics.PotentialTerms.LargestAlias, zeros(15, 1));
        end
        function negligiblePriorGivesThePlainCriterion(testCase)
            schema = patworks.doe.FactorSchema("X" + (1:6));
            plan = patworks.doe.design(schema, Family="d-optimal", NumRuns=12, ...
                PotentialTerms="interactions", PriorSD=0.01, Seed=1);
            plain = patworks.doe.design(schema, Family="d-optimal", NumRuns=12, Seed=1);
            testCase.verifyEqual(plan.Diagnostics.LogDetInformation, ...
                plain.Diagnostics.LogDetInformation, AbsTol=1e-8);
        end
        function fixedRunsAndReplicatesEnterTheCriterion(testCase)
            % The plan has twice the searched runs but the prior only once. On
            % this grid a product is its own residual and has the range 2.
            schema = patworks.doe.FactorSchema("X" + (1:4));
            forced = array2table([1 1 1 1; .5 -1 0 1], VariableNames=cellstr("X" + (1:4)));
            for k = 1:3
                switch k
                    case 1, extra = {'NumRuns', 16};
                    case 2, extra = {'NumRuns', 17, 'CenterPoints', 1};
                    case 3, extra = {'NumRuns', 18, 'ForcedRuns', forced(1, :), 'CenterPoints', 1};
                end
                plan = patworks.doe.design(schema, 'Family', "d-optimal", 'Replicates', 2, ...
                    'PotentialTerms', "interactions", 'PriorSD', 2, 'Seed', 1, extra{:});
                z = plan.CodedRuns{:, :}; pairs = nchoosek(1:4, 2);
                X = [ones(size(z, 1), 1), z, z(:, pairs(:, 1)).*z(:, pairs(:, 2))/2];
                M = X.'*X + diag([zeros(1, 5), repmat(1/4, 1, 6)]);
                testCase.verifyEqual(plan.Provenance.Search.CriterionValue + 11*log(2), ...
                    log(det(M)), "Case " + k, AbsTol=1e-9);
            end
            % A forced run between the grid settings changes the residuals and
            % the range; its regression includes it once.
            plan = patworks.doe.design(schema, Family="d-optimal", NumRuns=9, ...
                PotentialTerms="interactions", ForcedRuns=forced(2, :), Seed=1);
            grid = cell(1, 4); [grid{:}] = ndgrid(-1:1);
            settings = [cell2mat(cellfun(@(g) g(:), grid, UniformOutput=false)); .5 -1 0 1];
            stated = @(z) [ones(size(z, 1), 1), z];
            products = @(z) z(:, pairs(:, 1)).*z(:, pairs(:, 2));
            B = stated(settings)\products(settings);
            residual = @(z) products(z) - stated(z)*B;
            span = max(residual(settings)) - min(residual(settings));
            z = plan.CodedRuns{:, :}; X = [stated(z), residual(z)./span];
            testCase.verifyEqual(plan.Provenance.Search.CriterionValue, ...
                log(det(X.'*X + diag([zeros(1, 5), ones(1, 6)]))), AbsTol=1e-9);
        end
        function curvatureIsPossible(testCase)
            % Squares only: their residual on a three-level grid is x^2 - 2/3.
            schema = doetest.processSchema();
            plan = patworks.doe.design(schema, Family="d-optimal", NumRuns=6, ...
                PotentialTerms="purequadratic", Seed=1);
            z = plan.CodedRuns{:, :}; X = [ones(6, 1), z, z.^2 - 2/3];
            testCase.verifyEqual(plan.Provenance.Search.CriterionValue, ...
                log(det(X.'*X + diag([0 0 0 1 1]))), AbsTol=1e-9);
            testCase.verifyEqual(plan.PotentialTerms.Terms, [2 0; 0 2]);
            % The same terms as a matrix, in the other order.
            again = patworks.doe.design(schema, Family="d-optimal", NumRuns=6, ...
                PotentialTerms=[0 2; 2 0], Seed=1);
            testCase.verifyEqual(again.PhysicalRuns, plan.PhysicalRuns);
            testCase.verifyEqual(again.PotentialTerms.TermNames, ["pH^2" "Temperature^2"]);
            % A linear term can be the one that is only possible.
            plan = patworks.doe.design(schema, Family="d-optimal", NumRuns=4, ...
                Terms=[0 0; 1 0], PotentialTerms="interactions", Seed=1);
            testCase.verifyEqual(plan.PotentialTerms.TermNames, ["pH" "Temperature:pH"]);
            testCase.verifyEqual(plan.Provenance.Search.CriterionValue, log(4*4*2*2), AbsTol=1e-9);
        end

        % --- Categories and mixtures ----------------------------------------
        function twoLabelsCountAsTwoLevels(testCase)
            continuous = patworks.doe.FactorSchema(["Dose", "Column", "Time"], ...
                Levels=repmat({[-1 1]}, 1, 3));
            category = patworks.doe.FactorSchema(["Dose", "Column", "Time"], ...
                Types=["continuous" "categorical" "continuous"], Bounds=[-1 1; NaN NaN; -1 1], ...
                Levels={[-1 1], ["old" "new"], [-1 1]});
            for numRuns = 4:6
                call = @(schema) patworks.doe.design(schema, Family="d-optimal", ...
                    NumRuns=numRuns, PotentialTerms="interactions", Seed=1);
                numeric = call(continuous); text = call(category);
                % The indicator in the stated model is half as wide as a factor
                % from -1 to 1, so det is smaller by 2^2.
                testCase.verifyEqual(text.Provenance.Search.CriterionValue + 2*log(2), ...
                    numeric.Provenance.Search.CriterionValue, AbsTol=1e-8);
            end
        end
        function labelOrderDoesNotMatter(testCase)
            % Label c exists at the higher doses only. The value is that of an
            % independent Python search, and so it is in the next test.
            [d, e, c] = ndgrid(-1:1, -1:1, 1:3); keep = ~(c == 3 & d < 0);
            values = zeros(1, 3); orders = [1 2 3; 3 2 1; 2 3 1]; labels = ["a" "b" "c"];
            for k = 1:3
                schema = patworks.doe.FactorSchema(["Dose", "Time", "Column"], ...
                    Types=["continuous" "continuous" "categorical"], Bounds=[-1 1; -1 1; NaN NaN], ...
                    Levels={[], [], labels(orders(k, :))});
                candidates = table(d(keep), e(keep), reshape(labels(c(keep)), [], 1), ...
                    VariableNames={'Dose', 'Time', 'Column'});
                plan = patworks.doe.design(schema, Family="d-optimal", NumRuns=7, ...
                    Candidates=candidates, PotentialTerms="interactions", NumStarts=20, Seed=1);
                values(k) = plan.Provenance.Search.CriterionValue;
            end
            testCase.verifyEqual(values, repmat(7.520625704831467, 1, 3), AbsTol=1e-8);
            testCase.verifyEqual(height(plan.Diagnostics.PotentialTerms), 5);
        end
        function partOrderDoesNotMatter(testCase)
            % Blending is only possible in a mixture with bounds.
            names = ["A" "B" "C"]; bounds = [.1 .8; 0 .5; .1 .6]; values = zeros(1, 3);
            [j, i] = ndgrid(0:20, 0:20); part = [i(:), j(:), 20 - i(:) - j(:)]/20;
            part = part(all(part >= bounds(:, 1).' - 1e-9 & part <= bounds(:, 2).' + 1e-9, 2), :);
            part(:, 3) = 1 - part(:, 1) - part(:, 2);
            orders = [1 2 3; 3 2 1; 2 3 1];
            for k = 1:3
                at = orders(k, :);
                schema = patworks.doe.FactorSchema([names(at), "Temperature"], ...
                    Types=["mixture" "mixture" "mixture" "continuous"], Bounds=[bounds(at, :); -1 1]);
                rows = [repmat(part(:, at), 3, 1), repelem((-1:1).', size(part, 1))];
                candidates = array2table(rows, VariableNames=cellstr([names(at), "Temperature"]));
                plan = patworks.doe.design(schema, Family="d-optimal", NumRuns=9, ...
                    Candidates=candidates, PotentialTerms="quadratic", NumStarts=30, Seed=1);
                values(k) = plan.Provenance.Search.CriterionValue;
            end
            testCase.verifyEqual(values, repmat(6.059208551584497, 1, 3), AbsTol=1e-7);
            testCase.verifyEqual(plan.PotentialTerms.TermNames, ["B:C" "B:Temperature" ...
                "C:Temperature" "B^2" "C^2" "Temperature^2"]);
            testCase.verifyTrue(plan.Diagnostics.IsFullRank);
        end
        function generatedMixtureCandidatesWork(testCase)
            schema = patworks.doe.FactorSchema(["A", "B", "C"], Types=repmat("mixture", 1, 3), ...
                Bounds=[.2 .8; 0 .8; 0 .8]);
            plan = patworks.doe.design(schema, Family="d-optimal", NumRuns=5, ...
                PotentialTerms="quadratic", Seed=1);
            testCase.verifyEqual(plan.Provenance.MixturePoints, "vertices+edges+faces");
            testCase.verifyEqual(height(plan.Diagnostics.PotentialTerms), 3);
            testCase.verifyEqual(plan.Diagnostics.NumTerms, 3);
        end

        % --- What the plan can and cannot estimate ---------------------------
        function diagnosticsSayWhatIsEstimable(testCase)
            % Resolution IV: every interaction is estimable when the others are
            % zero, and none next to its partner.
            schema = patworks.doe.FactorSchema("X" + (1:4));
            plan = patworks.doe.design(schema, Family="d-optimal", NumRuns=8, ...
                PotentialTerms="interactions", Seed=1);
            report = plan.Diagnostics.PotentialTerms;
            testCase.verifyEqual(string(report.Properties.VariableNames), ...
                ["Term" "EstimableAlone" "EstimableTogether" "LargestAlias" "ShiftedTerm"]);
            testCase.verifyEqual(report.Term, plan.PotentialTerms.TermNames.');
            testCase.verifyEqual(report.EstimableAlone, true(6, 1));
            testCase.verifyEqual(report.EstimableTogether, false(6, 1));
            testCase.verifyEqual(report.LargestAlias, zeros(6, 1));
            testCase.verifyEqual(report.ShiftedTerm, strings(6, 1));
            testCase.verifyTrue(contains(plan.Diagnostics.Scope, "potential terms"));
            testCase.verifyTrue(isequaln(patworks.doe.diagnostics(plan), plan.Diagnostics));
            % Without the partners the first three can be estimated together.
            plan.PotentialTerms.Terms = plan.PotentialTerms.Terms(1:3, :);
            report = patworks.doe.diagnostics(plan).PotentialTerms;
            testCase.verifyEqual(report.EstimableTogether, true(3, 1));
        end
        function diagnosticsNameTheDisturbedTerm(testCase)
            % Three factors in four runs: X1*X2 is X3, X1*X3 is X2, X2*X3 is X1.
            schema = patworks.doe.FactorSchema("X" + (1:3));
            plan = patworks.doe.design(schema, Family="d-optimal", NumRuns=4, ...
                PotentialTerms="interactions", Seed=1);
            report = plan.Diagnostics.PotentialTerms;
            testCase.verifyEqual(plan.Diagnostics.Rank, 4);
            testCase.verifyEqual(report.EstimableAlone, false(3, 1));
            testCase.verifyEqual(report.EstimableTogether, false(3, 1));
            testCase.verifyEqual(report.LargestAlias, ones(3, 1), AbsTol=1e-12);
            testCase.verifyEqual(report.ShiftedTerm, ["X3"; "X2"; "X1"]);
            % With twice the runs everything can be estimated.
            plan = patworks.doe.design(schema, Family="d-optimal", NumRuns=8, ...
                PotentialTerms="interactions", Seed=1);
            testCase.verifyEqual(plan.Diagnostics.PotentialTerms.EstimableTogether, true(3, 1));
            % Runs that cannot estimate the model say nothing about other terms.
            plan.PhysicalRuns.X1(:) = 0; plan.CodedRuns.X1(:) = 0;
            info = patworks.doe.diagnostics(plan);
            testCase.verifyFalse(info.IsFullRank);
            testCase.verifyFalse(any(info.PotentialTerms.EstimableAlone));
            testCase.verifyEqual(info.PotentialTerms.LargestAlias, NaN(3, 1));
        end
        function termsMovedIntoTheModelHaveNoRow(testCase)
            % The diagnostics of the extended model, once a term is confirmed.
            schema = patworks.doe.FactorSchema("X" + (1:3));
            plan = patworks.doe.design(schema, Family="d-optimal", NumRuns=8, ...
                PotentialTerms="interactions", Seed=1);
            original = plan.Terms;
            plan.Terms = [original; 1 1 0];
            info = patworks.doe.diagnostics(plan);
            testCase.verifyEqual(info.NumTerms, 5);
            testCase.verifyTrue(info.IsFullRank);
            testCase.verifyEqual(info.PotentialTerms.Term, ["X1:X3"; "X2:X3"]);
            testCase.verifyEqual(info.PotentialTerms.EstimableTogether, true(2, 1));
            plan.Terms = [original; plan.PotentialTerms.Terms];
            report = patworks.doe.diagnostics(plan).PotentialTerms;
            testCase.verifyEqual(size(report), [0 5]);
            testCase.verifyEqual(report.Properties.VariableNames, ...
                info.PotentialTerms.Properties.VariableNames);
        end
        function squaresShiftTheInterceptOnly(testCase)
            % Corners only: a square is the intercept and no other term.
            schema = doetest.processSchema();
            runs = array2table([20 4; 20 8; 80 4; 80 8], VariableNames={'Temperature', 'pH'});
            plan = patworks.doe.design(schema, Family="d-optimal", NumRuns=4, ForcedRuns=runs, ...
                PotentialTerms="quadratic");
            testCase.verifyEqual(plan.Provenance.Engine, "native:fixed-runs");
            testCase.verifyFalse(isfield(plan.Provenance, 'Search'));
            report = plan.Diagnostics.PotentialTerms;
            testCase.verifyEqual(report.Term, ["Temperature:pH"; "Temperature^2"; "pH^2"]);
            testCase.verifyEqual(report.EstimableAlone, [true; false; false]);
            testCase.verifyEqual(report.EstimableTogether, [true; false; false]);
            testCase.verifyEqual(report.LargestAlias, zeros(3, 1));
            aliases = patworks.doe.aliasMatrix(plan, Omitted="potential");
            testCase.verifyEqual(aliases{"Intercept", :}, [0 1 1], AbsTol=1e-12);
        end
        function labelsAreJudgedTogether(testCase)
            % Six runs: both doses at every label, so both differences of slopes
            % are estimable; without label c at the high dose one is lost.
            schema = patworks.doe.FactorSchema(["Dose", "Column"], ...
                Types=["continuous" "categorical"], Bounds=[-1 1; NaN NaN], ...
                Levels={[-1 1], ["a" "b" "c"]});
            runs = table([-1; 1; -1; 1; -1; 1], ["a"; "a"; "b"; "b"; "c"; "c"], ...
                VariableNames={'Dose', 'Column'});
            call = @(rows) patworks.doe.design(schema, Family="d-optimal", NumRuns=numel(rows), ...
                ForcedRuns=runs(rows, :), PotentialTerms="interactions");
            plan = call(1:6); report = plan.Diagnostics.PotentialTerms;
            testCase.verifyEqual(report.Term, ["Dose:Column=b"; "Dose:Column=c"]);
            testCase.verifyEqual(report.EstimableAlone, true(2, 1));
            plan = call(1:5); report = plan.Diagnostics.PotentialTerms;
            testCase.verifyEqual(report.EstimableAlone, [true; false]);
            testCase.verifyEqual(report.EstimableTogether, [true; false]);
        end

        % --- Plans without the option and after the plan ----------------------
        function otherPlansHaveNoTrace(testCase)
            plan = patworks.doe.design(doetest.processSchema(), Family="d-optimal", NumRuns=6, Seed=1);
            testCase.verifyFalse(isfield(plan, 'PotentialTerms'));
            testCase.verifyFalse(isfield(plan.Diagnostics, 'PotentialTerms'));
            testCase.verifyFalse(contains(plan.Diagnostics.Scope, "potential"));
            testCase.verifyEqual(plan.Provenance.Engine, "native:modified-fedorov");
            testCase.verifyError(@() patworks.doe.aliasMatrix(plan, Omitted="potential"), ...
                'patworks:doe:PotentialTerms');
            % The defaults may be stated.
            again = patworks.doe.design(doetest.processSchema(), Family="d-optimal", NumRuns=6, ...
                Seed=1, PotentialTerms=[], PriorSD=1);
            testCase.verifyEqual(fieldnames(again), fieldnames(plan));
            testCase.verifyEqual(again.PhysicalRuns, plan.PhysicalRuns);
            testCase.verifyEqual(again.RunOrder, plan.RunOrder);
            testCase.verifyTrue(isequaln(again.Diagnostics, plan.Diagnostics));
            testCase.verifyTrue(isequaln(again.Provenance, plan.Provenance));
        end
        function orderOptionsAreAllowed(testCase)
            schema = patworks.doe.FactorSchema("X" + (1:4));
            call = @(varargin) patworks.doe.design(schema, 'Family', "d-optimal", 'NumRuns', 8, ...
                'PotentialTerms', "interactions", 'Seed', 1, varargin{:});
            plan = call('Blocks', repelem([1; 2], 4), 'HardToChange', "X1");
            plain = call();
            testCase.verifyEqual(plan.PhysicalRuns, plain.PhysicalRuns);
            testCase.verifyTrue(all(plan.RunOrder(1:4) <= 4));
            testCase.verifyFalse(plan.ErrorStructure.Structured);
        end
        function boundsDoNotMatter(testCase)
            wide = patworks.doe.FactorSchema("X" + (1:4));
            narrow = patworks.doe.FactorSchema("X" + (1:4), Bounds=repmat([3000 3010], 4, 1));
            call = @(schema) patworks.doe.design(schema, Family="d-optimal", NumRuns=9, ...
                Model="linear", PotentialTerms="quadratic", Seed=2);
            first = call(wide); second = call(narrow);
            testCase.verifyEqual(second.CodedRuns{:, :}, first.CodedRuns{:, :}, AbsTol=1e-9);
            testCase.verifyEqual(second.Provenance.Search.CriterionValue, ...
                first.Provenance.Search.CriterionValue, AbsTol=1e-8);
            testCase.verifyEqual(second.Diagnostics.PotentialTerms(:, 1:3), ...
                first.Diagnostics.PotentialTerms(:, 1:3));
        end
        function exportHoldsThePotentialTerms(testCase)
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            plan = patworks.doe.design(doetest.processSchema(), Family="d-optimal", NumRuns=4, ...
                PotentialTerms="quadratic", PriorSD=2, Seed=1);
            file = fullfile(folder, 'plan.json');
            patworks.doe.exportPlan(plan, file);
            saved = jsondecode(fileread(file));
            testCase.verifyEqual(saved.PotentialTerms.PriorSD, 2);
            testCase.verifyEqual(saved.PotentialTerms.Terms, plan.PotentialTerms.Terms);
            testCase.verifyEqual(string({saved.Diagnostics.PotentialTerms.Term}).', ...
                plan.PotentialTerms.TermNames.');
            testCase.verifyEqual([saved.Diagnostics.PotentialTerms.EstimableAlone].', ...
                plan.Diagnostics.PotentialTerms.EstimableAlone);
        end

        % --- Rules ------------------------------------------------------------
        function optionRules(testCase)
            schema = doetest.processSchema();
            optimal = @(varargin) patworks.doe.design(schema, 'Family', "d-optimal", ...
                'NumRuns', 8, 'NumStarts', 1, varargin{:});
            wish = {'PotentialTerms', "interactions"};
            mixture = @(varargin) patworks.doe.design(doetest.mixtureSchema(), ...
                'Family', "d-optimal", 'NumRuns', 8, 'NumStarts', 1, varargin{:});
            labels = patworks.doe.FactorSchema(["Dose", "Column"], ...
                Types=["continuous" "categorical"], Bounds=[-1 1; NaN NaN], ...
                Levels={[], ["a" "b" "c"]});
            category = @(varargin) patworks.doe.design(labels, 'Family', "d-optimal", ...
                'NumRuns', 8, 'NumStarts', 1, varargin{:});
            rules = { ...
                "FamilyOption", @() patworks.doe.design(schema, wish{:}); ...
                "FamilyOption", @() patworks.doe.design(schema, 'Family', "i-optimal", ...
                    'NumRuns', 8, wish{:}); ...
                "PotentialTerms", @() optimal('PriorSD', 2); ...
                "PotentialTerms", @() optimal(wish{:}, 'HardToChange', "pH", 'NumWholePlots', 4); ...
                "PotentialTerms", @() optimal(wish{:}, 'Blocks', repelem([1; 2], 4), ...
                    'BlockEffects', "fixed"); ...
                "PotentialTerms", @() optimal(wish{:}, 'Model', "interactions"); ...
                "PotentialTerms", @() optimal('PotentialTerms', [1 0; 2 0]); ...
                "PotentialTerms", @() optimal('PotentialTerms', [0 0; 2 0]); ...
                "PotentialTerms", @() optimal('PotentialTerms', [2 0; 2 0]); ...
                "PotentialTerms", @() optimal('PotentialTerms', [2 0 0]); ...
                "PotentialTerms", @() optimal('PotentialTerms', [3 0]); ...          % three levels
                "PotentialTerms", @() mixture(wish{:}); ...                          % no squares
                "PotentialTerms", @() mixture('PotentialTerms', [2 0]); ...
                "PotentialTerms", @() mixture('PotentialTerms', [3 0]); ...
                "PotentialTerms", @() category('PotentialTerms', [1 1 0]); ...       % one label
                "PotentialTerms", @() category('PotentialTerms', [0 2 0; 0 0 2]); ...
                "PotentialTerms", @() category('PotentialTerms', [2 1 0; 2 0 1])};   % no Dose^2
            for k = 1:size(rules, 1)
                testCase.verifyError(rules{k, 2}, char("patworks:doe:" + rules{k, 1}), "Rule " + k);
            end
            for value = [0 -1 NaN]
                testCase.verifyError(@() optimal(wish{:}, 'PriorSD', value), ...
                    'MATLAB:validators:mustBeGreaterThanOrEqual');
            end
            testCase.verifyError(@() optimal(wish{:}, 'PriorSD', 11), ...
                'MATLAB:validators:mustBeLessThanOrEqual');
            testCase.verifyError(@() optimal('PotentialTerms', "linear"), ...
                'MATLAB:validators:mustBeMember');
            testCase.verifyError(@() optimal('PotentialTerms', [1.5 0]), ...
                'MATLAB:validators:mustBeInteger');
            % The missing term of lower order may itself be a potential term.
            plan = category('PotentialTerms', [2 1 0; 2 0 1; 2 0 0]);
            testCase.verifyEqual(plan.PotentialTerms.TermNames, ...
                ["Dose^2:Column=b" "Dose^2:Column=c" "Dose^2"]);
            plan = mixture('PotentialTerms', [2 0; 1 1; 0 2]);
            testCase.verifyEqual(plan.Diagnostics.NumTerms, 3);
        end
        function messagesNameTheTerm(testCase)
            two = patworks.doe.FactorSchema(["Temperature", "pH"], Levels={[-1 1], [-1 0 1]});
            message = messageOf(testCase, @() patworks.doe.design(two, Family="d-optimal", ...
                NumRuns=5, PotentialTerms="quadratic"));
            testCase.verifyTrue(contains(message, "Temperature^2") && contains(message, "Levels"));
            message = messageOf(testCase, @() patworks.doe.design(doetest.mixtureSchema(), ...
                Family="d-optimal", NumRuns=5, PotentialTerms="interactions"));
            testCase.verifyTrue(contains(message, "1 of the 3 terms") && contains(message, "quadratic"));
            % The product of two parts is in the model, their squares are not.
            message = messageOf(testCase, @() patworks.doe.design(doetest.mixtureSchema(), ...
                Family="d-optimal", NumRuns=8, Model="interactions", PotentialTerms="quadratic"));
            testCase.verifyTrue(contains(message, "model holds 1 and PotentialTerms 2 of the 3 terms"));
            message = messageOf(testCase, @() patworks.doe.design(two, Family="d-optimal", ...
                NumRuns=5, PotentialTerms=[1 1; 0 1]));
            testCase.verifyTrue(contains(message, "already holds pH;"));
        end
    end
end

function message = messageOf(testCase, call)
    % The text of the error patworks:doe:PotentialTerms that CALL has to raise.
    message = "";
    try
        call();
        testCase.verifyFail("No error was raised.");
    catch problem
        testCase.verifyEqual(string(problem.identifier), "patworks:doe:PotentialTerms");
        message = string(problem.message);
    end
end
