classdef DOEJoinResultsTest < matlab.unittest.TestCase
    %DOEJoinResultsTest - Check that measured results are never misread
    properties (TestParameter)
        % Texts in the result column, the numbers expected (empty: refused)
        % and the mark. The second list is for files whose columns are
        % separated by semicolons.
        numbers = struct( ...
            'points', {{["85.3" "78"], [85.3 78], "point"}}, ...
            'commas', {{["85,3" "78"], [85.3 78], "comma"}}, ...
            'unclearComma', {{"1,234", [], ""}}, ...
            'commaSettled', {{["1,234" "85,3"], [1.234 85.3], "comma"}}, ...
            'commaAgainstPoint', {{["1,234" "85.3"], [], ""}}, ...
            'pointAlone', {{"1.234", 1.234, "unknown"}}, ...
            'pointSettled', {{["1.234" "85.3"], [1.234 85.3], "point"}}, ...
            'leadingZero', {{"0,123", 0.123, "comma"}}, ...
            'fourDigits', {{"1234,5", 1234.5, "comma"}}, ...
            'commaThousands', {{"1,234.5", 1234.5, "point"}}, ...
            'bothMarks', {{["85.3" "85,3"], [85.3 85.3], "mixed"}}, ...
            'bothMarksUnclear', {{["85.3" "85,3" "1,234"], [], ""}}, ...
            'notAvailable', {{"n/a", [], ""}}, ...
            'twoThousands', {{"1,234,567", [], ""}}, ...
            'exponent', {{["-1,5e-3" ""], [-0.0015 NaN], "comma"}}, ...
            'wholeNumbers', {{["12" "+3" "-4" "1e3"], [12 3 -4 1000], "unknown"}}, ...
            'missingNumber', {{["NaN" " " "7.5"], [NaN NaN 7.5], "point"}}, ...
            'belowLimit', {{"<0.05", [], ""}}, ...
            'percent', {{"12 %", [], ""}}, ...
            'infinite', {{"1e999", [], ""}}, ...
            'infinity', {{"Inf", [], ""}}, ...
            'unfinished', {{"85,", [], ""}})
        numbersWithSemicolons = struct( ...
            'unclearCommaSemicolon', {{"1,234", 1.234, "comma"}}, ...
            'pointAgainstComma', {{["1.234" "85,3"], [], ""}}, ...
            'pointThousands', {{"1.234,5", 1234.5, "comma"}}, ...
            'pointAloneSemicolon', {{"1.234", [], ""}}, ...
            'blankThousands', {{"1 234,5", [], ""}}, ...
            'date', {{"01-03-2026", [], ""}})
        badRows = struct( ...
            'unknownRun', {{["RunID,Yield"; "RUN-000009,1"], 'patworks:doe:ExtraRunID'}}, ...
            'repeatedRun', {{["RunID,Yield"; "RUN-000001,1"; "RUN-000001,"], 'patworks:doe:DuplicateRunID'}}, ...
            'valueWithoutRun', {{["RunID,Yield"; "RUN-000001,1"; ",1"], 'patworks:doe:RunIdentity'}}, ...
            'noRunIDs', {{["Run,Yield"; "RUN-000001,1"], 'patworks:doe:ResultColumns'}}, ...
            'noResult', {{["RunID,pH"; "RUN-000001,4"], 'patworks:doe:ResultColumns'}}, ...
            'repeatedName', {{["RunID,Yield,Yield"; "RUN-000001,1,2"], 'patworks:doe:ResultColumns'}}, ...
            'valueWithoutName', {{["RunID,Yield,"; "RUN-000001,1,2"], 'patworks:doe:ResultColumns'}}, ...
            'splitNumber', {{["RunID,Yield"; "RUN-000001,85,3"], 'patworks:doe:ResultColumns'}}, ...
            'splitNumberKeepsLastCell', {{["RunID,Yield,Impurity"; "RUN-000001,85,3,"], ...
                'patworks:doe:ResultColumns'}}, ...
            'splitNumberBesideFactors', {{["RunID,Temperature,pH,Yield,Impurity"; ...
                "RUN-000001,20,4,85,3,"], 'patworks:doe:ResultColumns'}}, ...
            'splitThousandsShortRow', {{["RunID,Yield,Impurity,Water"; "RUN-000001,1,234.5"], ...
                'patworks:doe:ResultColumns'}}, ...
            'splitPointThousandsShortRow', {{["RunID,Yield,Impurity,Water"; "RUN-000001,1.234,5"], ...
                'patworks:doe:ResultColumns'}}, ...
            'splitNumberShortRow', {{["RunID,Yield,Impurity,Water"; "RUN-000001,85,3"], ...
                'patworks:doe:ResultColumns'}}, ...
            'splitSettingShortRow', {{["RunID,pH,Yield,Impurity"; "RUN-000001,5,4"], ...
                'patworks:doe:ResultColumns'}}, ...
            'splitNoteShortRow', {{["RunID,Note,Yield,Impurity"; "RUN-000001,80,5"], ...
                'patworks:doe:ResultColumns'}}, ...
            'splitNumberInNoteShortRow', {{["RunID,Note,Yield,Impurity"; "RUN-000001,it was 80,5"], ...
                'patworks:doe:ResultColumns'}}, ...
            'splitNoteOfARunSheet', {{["RunID,Temperature,pH,State,Note,Yield,Impurity"; ...
                "RUN-000001,20,4,,80,5"], 'patworks:doe:ResultColumns'}}, ...
            'openQuote', {{["RunID,Yield"; "RUN-000001,""1"; "RUN-000002,2"], 'patworks:doe:ResultColumns'}}, ...
            'empty', {{"", 'patworks:doe:ResultColumns'}})
    end
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(mfilename('fullpath'))));
        end
    end
    methods (Test)
        function runsAreMatchedByID(testCase)
            plan = processPlan();
            ids = plan.RunIDs;
            filled = table(ids([3 1 4]), [30; 10; NaN], ["3.5"; "1.5"; ""], ...
                VariableNames=["RunID", "Yield", "Impurity"]);
            [results, info] = patworks.doe.joinResults(plan, filled);
            testCase.verifyEqual(results, table(ids, [10; NaN; 30; NaN], [1.5; NaN; 3.5; NaN], ...
                VariableNames=["RunID", "Yield", "Impurity"]));
            testCase.verifyEqual(info.ResponseNames, ["Yield", "Impurity"]);
            testCase.verifyEqual(info.NumMeasured, [2 2]);
            testCase.verifyEqual(info.MissingRunIDs, ids([2 4]));
            testCase.verifyEmpty(info.ChangedSettings);
            testCase.verifyEqual(info.DecimalMark, "point");
        end
        function readsTheTextsOfAFile(testCase, numbers)
            testCase.verifyTextsOfAFile(numbers, ",");
        end
        function readsTheTextsOfASemicolonFile(testCase, numbersWithSemicolons)
            testCase.verifyTextsOfAFile(numbersWithSemicolons, ";");
        end
        function readsTheTextsOfATable(testCase, numbers)
            [texts, expected, mark] = numbers{:};
            plan = processPlan();
            filled = table(plan.RunIDs(1:numel(texts)), texts(:), VariableNames=["RunID", "Yield"]);
            asCells = filled;
            asCells.Yield = cellstr(filled.Yield);
            for source = {filled, asCells}
                if isempty(expected)
                    testCase.verifyError(@() patworks.doe.joinResults(plan, source{1}), ...
                        'patworks:doe:ResultColumns');
                else
                    [results, info] = patworks.doe.joinResults(plan, source{1});
                    testCase.verifyEqual(results.Yield(1:numel(texts)), expected(:), RelTol=1e-15);
                    testCase.verifyEqual(info.DecimalMark, mark);
                end
            end
        end
        function refusalNamesRunColumnAndBothReadings(testCase)
            plan = processPlan();
            file = testCase.write("results.csv", ["RunID,Yield"; "RUN-000002,""1,234"""]);
            message = messageOf(@() patworks.doe.joinResults(plan, file));
            testCase.verifySubstring(message, ...
                'Run RUN-000002, Yield: "1,234" can be read as 1.234 or 1234. Write 1.2340 or 1234,');
            % Either of the two proposed texts is then read as it was meant.
            for proposal = {"1.2340", 1.234; "1234", 1234}.'
                file = testCase.write("results.csv", ["RunID,Yield"; "RUN-000002," + proposal{1}]);
                results = patworks.doe.joinResults(plan, file);
                testCase.verifyEqual(results.Yield(2), proposal{2});
            end
            file = testCase.write("results.csv", ["RunID;Yield"; "RUN-000003;100.000"]);
            testCase.verifySubstring(messageOf(@() patworks.doe.joinResults(plan, file)), ...
                'Run RUN-000003, Yield: "100.000" can be read as 100 or 100000. Write 100,0000 or 100000,');
            file = testCase.write("results.csv", ["RunID,Yield"; "RUN-000004,n/a"]);
            testCase.verifySubstring(messageOf(@() patworks.doe.joinResults(plan, file)), ...
                'Run RUN-000004, Yield: "n/a" is not a number.');
        end
        function oneDecisionForAllColumns(testCase)
            plan = processPlan();
            file = testCase.write("results.csv", ["RunID,Yield,Impurity"; ...
                "RUN-000001,""85,3"",""1,234"""; "RUN-000002,78,"]);
            results = patworks.doe.joinResults(plan, file);
            testCase.verifyEqual(results{:, 2:3}, [85.3 1.234; 78 NaN; NaN NaN; NaN NaN]);
        end
        function plannedSettingsShowTheDecimalMark(testCase)
            schema = patworks.doe.FactorSchema(["Speed", "pH"], Bounds=[1200 1500; 4.5 7.5]);
            plan = patworks.doe.design(schema, Randomize=false);
            % Points in the factor cells: semicolons no longer prove a comma.
            file = testCase.write("results.csv", ["RunID;pH;Yield"; "RUN-000001;4.5;""1,234"""]);
            testCase.verifyError(@() patworks.doe.joinResults(plan, file), ...
                'patworks:doe:ResultColumns');
            % 1,200 is the planned 1200, so commas separate thousands here.
            file = testCase.write("results.csv", ["RunID;Speed;Yield"; "RUN-000001;1,200;1,234"]);
            testCase.verifyError(@() patworks.doe.joinResults(plan, file), ...
                'patworks:doe:ResultColumns');
            % Decimal commas in the factor cells settle the result.
            file = testCase.write("results.csv", ["RunID,pH,Yield"; "RUN-000001,""4,5"",""1,234"""]);
            [results, info] = patworks.doe.joinResults(plan, file);
            testCase.verifyEqual(results.Yield(1), 1.234);
            testCase.verifyEqual(info.DecimalMark, "comma");
        end
        function refusesRowsThatCannotBeTrusted(testCase, badRows)
            file = testCase.write("results.csv", badRows{1});
            testCase.verifyError(@() patworks.doe.joinResults(processPlan(), file), badRows{2});
        end
        function emptyCellsPastTheLastColumn(testCase)
            % Between semicolons a comma splits nothing, so these are harmless.
            plan = processPlan();
            file = testCase.write("results.csv", ["RunID;Yield"; "RUN-000001;85,3;;"; "RUN-000002;78"]);
            results = patworks.doe.joinResults(plan, file);
            testCase.verifyEqual(results.Yield, [85.3; 78; NaN; NaN]);
            % Between commas an empty row can have any length.
            file = testCase.write("results.csv", ["RunID,Yield"; ",,,"; "RUN-000001,78"]);
            results = patworks.doe.joinResults(plan, file);
            testCase.verifyEqual(results.Yield, [78; NaN; NaN; NaN]);
            % A short row with a remark in words, or in quotes, is a good row.
            file = testCase.write("results.csv", ["RunID,Note,Yield,Impurity"; ...
                "RUN-000001,slow,78"; "RUN-000002,""80,5 at the end"",79"]);
            [results, info] = patworks.doe.joinResults(plan, file);
            testCase.verifyEqual(results.Yield, [78; 79; NaN; NaN]);
            testCase.verifyEqual(info.Notes, ["slow"; "80,5 at the end"; ""; ""]);
        end
        function changedSettingsGiveAWarning(testCase)
            plan = processPlan();        % 20, 80, 20, 80 degrees at pH 4, 4, 8, 8
            filled = table(plan.RunIDs, [20; 25; 20; 80], ["4"; ""; "8,0"; "7.9"], (1:4).', ...
                VariableNames=["RunID", "Temperature", "pH", "Yield"]);
            [results, info] = testCase.verifyWarning( ...
                @() patworks.doe.joinResults(plan, filled), 'patworks:doe:SettingsDiffer');
            testCase.verifyEqual(info.ChangedSettings, plan.RunIDs([2 4]));
            testCase.verifyEqual(results.Yield, (1:4).');
        end
        function categoriesAreCompared(testCase)
            schema = patworks.doe.FactorSchema(["Catalyst", "Dose"], ...
                Types=["categorical", "continuous"], Bounds=[NaN NaN; 0 10], Levels={["A", "B"], []});
            plan = patworks.doe.design(schema, Randomize=false);
            filled = patworks.doe.planRunSheet(plan);
            filled.Yield = (1:4).';
            [~, info] = testCase.verifyWarningFree(@() patworks.doe.joinResults(plan, filled));
            testCase.verifyEmpty(info.ChangedSettings);
            filled.Catalyst(2) = "C";
            [~, info] = testCase.verifyWarning(@() patworks.doe.joinResults(plan, filled), ...
                'patworks:doe:SettingsDiffer');
            testCase.verifyEqual(info.ChangedSettings, plan.RunIDs(2));
        end
        function exportedSheetComesBackInStandardOrder(testCase)
            plan = patworks.doe.design(doetest.processSchema(), Family="latin-hypercube", ...
                NumRuns=9, Seed=5);
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file = string(fullfile(folder, "sheet.csv"));
            patworks.doe.exportPlan(plan, file);
            lines = readlines(file);
            lines = lines(lines ~= "");
            yields = string(100 + plan.RunOrder);      % the standard row, plus 100
            yields(7:9) = "";
            writelines(lines + "," + ["Yield"; yields], file);
            [results, info] = testCase.verifyWarningFree(@() patworks.doe.joinResults(plan, file));
            expected = 100 + (1:9).';
            expected(plan.RunOrder(7:9)) = NaN;
            testCase.verifyEqual(results.RunID, plan.RunIDs);
            testCase.verifyEqual(results.Yield, expected);
            testCase.verifyEqual(info.NumMeasured, 6);
            testCase.verifyEqual(info.MissingRunIDs, plan.RunIDs(sort(plan.RunOrder(7:9))));
            % A spreadsheet drops the empty cells at the end of these rows.
            writelines([lines(1) + ",Yield"; lines(2:7) + "," + yields(1:6); lines(8:10)], file);
            testCase.verifyEqual(patworks.doe.joinResults(plan, file), results);
        end
        function readsTheFormsThatSpreadsheetsWrite(testCase)
            plan = processPlan();
            name = "T" + char(248) + "rstof (%)";      % a Danish letter
            lines = ["Batch 12;;"; "RunID;" + name + ";Note"; ...
                "RUN-000002;85,3;""quoted """"; """"text"""""""; ";;"; "RUN-000001;1,234;"];
            text = char(strjoin(lines, [char(13) newline]) + char(13) + newline);
            expected = [1.234; 85.3; NaN; NaN];
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file = string(fullfile(folder, "results.csv"));
            encodings = {uint8([239 187 191]), 'UTF-8'; uint8.empty(1, 0), 'UTF-8'; ...
                uint8.empty(1, 0), 'windows-1252'; uint8([255 254]), 'UTF-16LE'};
            for k = 1:size(encodings, 1)
                writeBytes(file, [encodings{k, 1}, unicode2native(text, encodings{k, 2})]);
                results = patworks.doe.joinResults(plan, file, ResponseNames=name);
                testCase.verifyEqual(string(results.Properties.VariableNames), ["RunID", name]);
                testCase.verifyEqual(results.(name), expected, RelTol=1e-15);
            end
        end
        function readsAWorkbook(testCase)
            plan = processPlan();
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file = string(fullfile(folder, "results.xlsx"));
            writecell({'RunID', 'Yield', 'Impurity'; 'RUN-000003', 85.3, '1,25'; ...
                'RUN-000001', '78', ''; 'RUN-000002', '', '1,234'}, file);
            [results, info] = patworks.doe.joinResults(plan, file);
            testCase.verifyEqual(results.Yield, [78; NaN; 85.3; NaN]);
            testCase.verifyEqual(results.Impurity, [NaN; 1.234; 1.25; NaN]);
            testCase.verifyEqual(info.DecimalMark, "comma");
            % A text stays a text until the rule has seen it, a number a number.
            file = string(fullfile(folder, "unclear.xlsx"));
            writecell({'RunID', 'Yield'; 'RUN-000001', '1,234'; 'RUN-000002', 1234}, file);
            testCase.verifySubstring(messageOf(@() patworks.doe.joinResults(plan, file)), ...
                'Run RUN-000001, Yield: "1,234" can be read as 1.234 or 1234.');
            % Spreadsheets turn some entries into dates.
            file = string(fullfile(folder, "date.xlsx"));
            writecell({'RunID', 'Yield'; 'RUN-000001', datetime(2026, 3, 1)}, file);
            testCase.verifyError(@() patworks.doe.joinResults(plan, file), ...
                'patworks:doe:ResultColumns');
        end
        function cellsThatAreNoNumbersAreRefused(testCase)
            plan = processPlan();
            ids = plan.RunIDs(1:2);
            for value = {[true; false], datetime(2026, 3, [1; 2]), [1; Inf], [1 2; 3 4], ...
                    {1; true}, [1; 2i]}
                filled = table(ids, value{1}, VariableNames=["RunID", "Yield"]);
                testCase.verifyError(@() patworks.doe.joinResults(plan, filled), ...
                    'patworks:doe:ResultColumns');
            end
            filled = table(ids, {1.5; '2,5'}, int32([3; 4]), VariableNames=["RunID", "Yield", "Count"]);
            results = patworks.doe.joinResults(plan, filled);
            testCase.verifyEqual(results{1:2, 2:3}, [1.5 3; 2.5 4]);
        end
        function responseNamesChooseColumns(testCase)
            plan = processPlan();
            filled = table(plan.RunIDs(1:2), ["a"; "b"], [1; 2], [3; 4], ...
                VariableNames=["RunID", "Comment", "Yield", "Impurity"]);
            hint = 'name the ones that do with ResponseNames';
            for comment = {["a"; "b"], datetime(2026, 3, [1; 2]), [true; false]}
                other = filled;
                other.Comment = comment{1};
                testCase.verifySubstring(messageOf(@() patworks.doe.joinResults(plan, other)), hint);
                % No such advice for a column that was asked for.
                message = messageOf(@() patworks.doe.joinResults(plan, other, ResponseNames="Comment"));
                testCase.verifySubstring(message, 'Run RUN-000001, Comment');
                testCase.verifyThat(message, ...
                    ~matlab.unittest.constraints.ContainsSubstring(hint));
            end
            results = patworks.doe.joinResults(plan, filled, ResponseNames=["Impurity", "Yield"]);
            testCase.verifyEqual(string(results.Properties.VariableNames), ["RunID", "Impurity", "Yield"]);
            testCase.verifyEqual(results{1:2, 2:3}, [3 1; 4 2]);
            for names = {"Purity", "RunID", ["Yield", "Yield"], strings(1, 0), 5, struct('Bad', 1)}
                testCase.verifyError(@() patworks.doe.joinResults(plan, filled, ...
                    ResponseNames=names{1}), 'patworks:doe:ResultColumns');
            end
        end
        function nothingMeasuredYet(testCase)
            plan = processPlan();
            file = testCase.write("results.csv", "RunID,Yield");
            [results, info] = patworks.doe.joinResults(plan, file);
            testCase.verifyEqual(results.Yield, NaN(4, 1));
            testCase.verifyEqual(info.NumMeasured, 0);
            testCase.verifyEqual(info.MissingRunIDs, plan.RunIDs);
        end
        % --- Several sources ---------------------------------------------------
        function sourcesFillEachOther(testCase)
            % A column in one file only, runs in one file only, an empty cell
            % against a filled one in both directions, and a table in the list.
            plan = processPlan();
            first = testCase.write("round1.csv", ["RunID,Yield,Impurity"; ...
                "RUN-000001,81,"; "RUN-000002,82,0.2"]);
            second = testCase.write("round2.csv", ["RunID,Purity,Yield"; ...
                "RUN-000003,97,83"; "RUN-000002,96,"]);
            third = table(plan.RunIDs([4 1]), [NaN; 0.1], VariableNames=["RunID", "Impurity"]);
            expected = table(plan.RunIDs, [81; 82; 83; NaN], [0.1; 0.2; NaN; NaN], [NaN; 96; 97; NaN], ...
                VariableNames=["RunID", "Yield", "Impurity", "Purity"]);
            [results, info] = testCase.verifyWarningFree( ...
                @() patworks.doe.joinResults(plan, {first, second, third}));
            testCase.verifyEqual(results, expected);
            testCase.verifyEqual(info.ResponseNames, ["Yield", "Impurity", "Purity"]);
            testCase.verifyEqual(info.NumMeasured, [3 2 2]);
            testCase.verifyEqual(info.MissingRunIDs, plan.RunIDs(4));
            testCase.verifyEqual(info.DecimalMark, ["point", "unknown", "unknown"]);
            % A string array of files; the same value in both is no conflict.
            again = testCase.write("again.csv", ["RunID,Yield"; "RUN-000001,81.0"]);
            results = patworks.doe.joinResults(plan, [first, second, again], ResponseNames=["Purity", "Yield"]);
            testCase.verifyEqual(results, expected(:, ["RunID", "Purity", "Yield"]));
            % One entry in a list is as the entry itself.
            testCase.verifyEqual(patworks.doe.joinResults(plan, {char(first)}), ...
                patworks.doe.joinResults(plan, first));
        end
        function everySourceHasItsOwnDecimalMark(testCase)
            plan = processPlan();
            comma = testCase.write("comma.csv", ["RunID;Yield"; "RUN-000001;85,3"; "RUN-000002;1,234"]);
            point = testCase.write("point.csv", ["RunID,Yield"; "RUN-000003,85.3"; "RUN-000004,1.234"]);
            [results, info] = patworks.doe.joinResults(plan, [comma, point]);
            testCase.verifyEqual(results.Yield, [85.3; 1.234; 85.3; 1.234], RelTol=1e-15);
            testCase.verifyEqual(info.DecimalMark, ["comma", "point"]);
        end
        function sourcesThatDisagree(testCase)
            plan = processPlan();
            first = testCase.write("round1.csv", ["RunID,pH,Yield,State"; "RUN-000001,4,81,"; ...
                "RUN-000002,4,82,failed"; "RUN-000003,8,83,"]);
            corrected = {["RunID,Yield"; "RUN-000001,18"], [18; NaN; 83; NaN], ["made"; "failed"; "made"; ""], ...
                    4, 'Run RUN-000001, Yield: 81 in '; ...
                ["RunID,Yield,State"; "RUN-000002,82,made"], [81; 82; 83; NaN], ["made"; "made"; "made"; ""], ...
                    4, 'Run RUN-000002, State: failed in '; ...
                ["RunID,State"; "RUN-000002,skipped"], [81; NaN; 83; NaN], ["made"; "skipped"; "made"; ""], ...
                    4, 'Run RUN-000002, State: failed in '; ...
                ["RunID,pH"; "RUN-000003,7.5"], [81; NaN; 83; NaN], ["made"; "failed"; "made"; ""], ...
                    7.5, 'Run RUN-000003, pH: 8 in '};
            expectedPH = plan.PhysicalRuns.pH;
            for k = 1:size(corrected, 1)
                file = testCase.write("fix.csv", corrected{k, 1});
                message = messageOf(@() patworks.doe.joinResults(plan, [first, file]));
                testCase.verifySubstring(message, corrected{k, 5});
                testCase.verifySubstring(message, char(first));
                testCase.verifySubstring(message, char(file));
                testCase.verifyError(@() patworks.doe.joinResults(plan, [first, file]), ...
                    'patworks:doe:ResultsConflict');
                state = warning('off', 'patworks:doe:SettingsDiffer');
                restore = onCleanup(@() warning(state));
                [results, info, joined] = patworks.doe.joinResults(plan, [first, file], Conflicts="last");
                clear restore
                testCase.verifyEqual(results.Yield, corrected{k, 2});
                testCase.verifyEqual(joined.RunStates, corrected{k, 3});
                isChanged = corrected{k, 4} == 7.5;
                expected = expectedPH;
                if isChanged, expected(3) = 7.5; end
                testCase.verifyEqual(joined.MadeRuns.pH, expected);
                testCase.verifyEqual(numel(info.ChangedSettings), double(isChanged));
            end
        end
        function problemsNameTheSource(testCase)
            plan = processPlan();
            good = testCase.write("good.csv", ["RunID,Yield"; "RUN-000001,1"]);
            bad = testCase.write("bad.csv", ["RunID,Yield"; "RUN-000002,n/a"]);
            message = messageOf(@() patworks.doe.joinResults(plan, [good, bad]));
            testCase.verifySubstring(message, 'bad.csv: Run RUN-000002, Yield: "n/a" is not a number.');
            unknown = table("RUN-000009", 1, VariableNames=["RunID", "Yield"]);
            testCase.verifySubstring(messageOf(@() patworks.doe.joinResults(plan, {good, unknown})), ...
                'source 2: The plan has no run RUN-000009.');
            noIDs = testCase.write("none.csv", ["Run,Yield"; "RUN-000002,1"]);
            testCase.verifyError(@() patworks.doe.joinResults(plan, [good, noIDs]), ...
                'patworks:doe:ResultColumns');
            testCase.verifyError(@() patworks.doe.joinResults(plan, [good, good], ...
                ResponseNames="Purity"), 'patworks:doe:ResultColumns');
            for wrong = {{}, strings(1, 0), {good, 5}, {good, [good, bad]}, {{good}}}
                testCase.verifyError(@() patworks.doe.joinResults(plan, wrong{1}), ...
                    'patworks:doe:ResultsFile');
            end
        end

        % --- States of the runs and settings that were used ----------------------
        function statesOfRuns(testCase)
            plan = roundPlan();                              % 4 runs and 3 in round 2
            sheet = patworks.doe.planRunSheet(plan);
            sheet.State = ["Failed"; " withdrawn "; "skipped"; ""; ""; "made"; "made"];
            sheet.Note(2) = "wrong vial";
            sheet.Yield = [1; 2; NaN; 4; NaN; 6; NaN];
            [results, info, joined] = testCase.verifyWarningFree( ...
                @() patworks.doe.joinResults(plan, sheet));
            testCase.verifyEqual(string(results.Properties.VariableNames), ["RunID", "Yield"]);
            testCase.verifyEqual(results.Yield, [NaN; NaN; NaN; 4; NaN; 6; NaN]);
            testCase.verifyEqual(info.NumMeasured, 2);
            testCase.verifyEqual(info.Notes, [""; "wrong vial"; strings(5, 1)]);
            % The last run is called made, but nothing is known of its result.
            testCase.verifyEqual(joined.RunStates, ["failed"; "withdrawn"; "skipped"; "made"; ""; "made"; ""]);
            testCase.verifyEqual(joined.MadeRuns, plan.PhysicalRuns);
            changed = rmfield(joined, {'RunStates', 'MadeRuns'});
            testCase.verifyTrue(isequaln(changed, rmfield(plan, {'RunStates', 'MadeRuns'})));
            for wrong = {"lost", "ok"}
                sheet.State(5) = wrong{1};
                testCase.verifyError(@() patworks.doe.joinResults(plan, sheet), 'patworks:doe:RunState');
            end
            testCase.verifySubstring(messageOf(@() patworks.doe.joinResults(plan, sheet)), ...
                'Run RUN-000005, State: "ok"');
        end
        function sheetsFilledInWithReadtable(testCase)
            % readtable and writetable turn columns that are still empty into NaN.
            plan = roundPlan();
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file = string(fullfile(folder, "sheet.csv"));
            patworks.doe.exportPlan(plan, file, ResponseNames=["Yield", "Impurity"]);
            sheet = readtable(file, TextType="string");
            sheet.Yield = (81:87).';
            writetable(sheet, file);
            [results, info, joined] = testCase.verifyWarningFree(@() patworks.doe.joinResults(plan, file));
            testCase.verifyEqual(results.Yield, (81:87).');
            testCase.verifyEqual(results.Impurity, NaN(7, 1));
            testCase.verifyEqual(info.Notes, strings(7, 1));
            testCase.verifyEqual(joined.RunStates, repmat("made", 7, 1));
            testCase.verifyEqual(joined.MadeRuns, plan.PhysicalRuns);
            % The same words written out, also for settings; an empty row is empty.
            file = testCase.write("words.csv", ["RunID,Temperature,State,Note,Yield"; ...
                "RUN-000001,NaN,NaN,NaN,81"; "RUN-000002,80,<undefined>,NaT,NaN"; "NaN,NaN,NaN,NaN,NaN"]);
            [results, info, joined] = testCase.verifyWarningFree(@() patworks.doe.joinResults(plan, file));
            testCase.verifyEqual(results.Yield, [81; NaN(6, 1)]);
            testCase.verifyEqual(info.Notes, strings(7, 1));
            testCase.verifyEqual(joined.RunStates, ["made"; strings(6, 1)]);
            testCase.verifyEqual(joined.MadeRuns, plan.PhysicalRuns);
        end
        function notesKeepWhatASpreadsheetMadeOfThem(testCase)
            plan = processPlan();
            values = {datetime(2026, 3, 12); true; 80.5; minutes(5)};
            expected = [string(values{1}); "true"; "80.5"; string(values{4})];
            source = table(plan.RunIDs, values, (1:4).', VariableNames=["RunID", "Note", "Yield"]);
            [~, info] = patworks.doe.joinResults(plan, source);
            testCase.verifyEqual(info.Notes, expected);
            source.Note = [values{1}; NaT(3, 1)];
            [~, info] = patworks.doe.joinResults(plan, source);
            testCase.verifyEqual(info.Notes, [expected(1); strings(3, 1)]);
            source.Note = {[1 2 3]; ''; ''; ''};
            [~, info] = patworks.doe.joinResults(plan, source);
            testCase.verifyEqual(info.Notes, ["a value of type double"; strings(3, 1)]);
            % A state cannot be a date.
            source.State = {values{1}; ''; ''; ''};
            testCase.verifyError(@() patworks.doe.joinResults(plan, source), 'patworks:doe:RunState');
        end
        function statesStayUntilASheetSpeaks(testCase)
            plan = roundPlan();
            plan.RunStates = ["made"; "failed"; "withdrawn"; ""; ""; ""; ""];
            % No column State: a state of the plan holds, a result makes a run.
            short = table(plan.RunIDs([1 3 5]), [1; 3; 5], VariableNames=["RunID", "Yield"]);
            [results, ~, joined] = testCase.verifyWarningFree(@() patworks.doe.joinResults(plan, short));
            testCase.verifyEqual(results.Yield, [1; NaN; NaN; NaN; 5; NaN; NaN]);
            testCase.verifyEqual(joined.RunStates, ["made"; "failed"; "withdrawn"; ""; "made"; ""; ""]);
            % With the column an empty cell says that nothing is wrong.
            short.State = strings(3, 1);
            [results, ~, joined] = patworks.doe.joinResults(plan, short);
            testCase.verifyEqual(results.Yield, [1; NaN; 3; NaN; 5; NaN; NaN]);
            testCase.verifyEqual(joined.RunStates, ["made"; "failed"; "made"; ""; "made"; ""; ""]);
        end
        function aSheetThatIsLeftOutIsNoticed(testCase)
            plan = roundPlan();
            first = table(plan.RunIDs(1:4), (1:4).', VariableNames=["RunID", "Yield"]);
            second = table(plan.RunIDs(5:7), (5:7).', VariableNames=["RunID", "Yield"]);
            [~, ~, plan] = testCase.verifyWarningFree(@() patworks.doe.joinResults(plan, {first, second}));
            testCase.verifyEqual(plan.RunStates, repmat("made", 7, 1));
            [results, ~, joined] = testCase.verifyWarning( ...
                @() patworks.doe.joinResults(plan, second), 'patworks:doe:ResultsMissing');
            testCase.verifyEqual(results.Yield, [NaN(4, 1); (5:7).']);
            testCase.verifyEqual(joined.RunStates, repmat("made", 7, 1));
            % A result that is given up on purpose is not missing.
            first.State = ["skipped"; ""; ""; ""];
            first.Yield(1) = NaN;
            [~, ~, joined] = testCase.verifyWarningFree( ...
                @() patworks.doe.joinResults(plan, {first, second}));
            testCase.verifyEqual(joined.RunStates, ["skipped"; repmat("made", 6, 1)]);
        end
        function settingsThatWereUsed(testCase)
            schema = patworks.doe.FactorSchema(["Catalyst", "Dose"], ...
                Types=["categorical", "continuous"], Bounds=[NaN NaN; 0 10], Levels={["A", "B"], []});
            plan = patworks.doe.design(schema, Randomize=false);      % A, B, A, B at 0, 0, 10, 10
            lines = ["RunID;Catalyst;Dose;Yield"; "RUN-000001;B;0,5;85,3"; "RUN-000002;;-0,5;1"; ...
                "RUN-000003;A;1,234;2"; "RUN-000004;B;10,0;"];
            file = testCase.write("used.csv", lines);
            [~, info, joined] = testCase.verifyWarning(@() patworks.doe.joinResults(plan, file), ...
                'patworks:doe:SettingsDiffer');
            testCase.verifyEqual(info.ChangedSettings, plan.RunIDs(1:3));
            testCase.verifyEqual(joined.PhysicalRuns, plan.PhysicalRuns);
            testCase.verifyEqual(joined.MadeRuns, table(["B"; "B"; "A"; "B"], [0.5; -0.5; 1.234; 10], ...
                VariableNames=["Catalyst", "Dose"]));
            % What is known stays, until a sheet gives the planned setting again.
            later = table(plan.RunIDs(2:3), [5; 6], VariableNames=["RunID", "Yield"]);
            state = warning('off', 'patworks:doe:ResultsMissing');
            testCase.addTeardown(@() warning(state));
            [~, ~, second] = patworks.doe.joinResults(joined, later);
            testCase.verifyEqual(second.MadeRuns, joined.MadeRuns);
            later.Dose = [0; NaN];
            [~, ~, third] = testCase.verifyWarning(@() patworks.doe.joinResults(joined, later), ...
                'patworks:doe:SettingsDiffer');
            testCase.verifyEqual(third.MadeRuns.Dose, [0.5; 0; 1.234; 10]);
        end
        function sheetsOfAllRoundsKeepTheSettingsUsed(testCase)
            % The second run is planned at 80 degrees and made at 57.
            plan = roundPlan();
            planned = plan.PhysicalRuns.Temperature;
            used = planned;
            used(2) = 57;
            first = patworks.doe.planRunSheet(plan, Rounds=1);
            first.Yield = (81:84).';
            first.Temperature(2) = 57;
            [~, ~, known] = testCase.verifyWarning(@() patworks.doe.joinResults(plan, first), ...
                'patworks:doe:SettingsDiffer');
            testCase.verifyEqual(known.MadeRuns.Temperature, used);
            % A sheet of all rounds, written before that was known and after it.
            % Only the new runs are filled in.
            before = patworks.doe.planRunSheet(plan);
            before.Yield = [NaN(4, 1); (85:87).'];
            after = patworks.doe.planRunSheet(known);
            testCase.verifyEqual(after.Temperature, used);
            testCase.verifyEqual(after.State, [repmat("made", 4, 1); strings(3, 1)]);
            after.Yield = before.Yield;
            for conflicts = ["error", "last"]
                for start = {plan, known}
                    for sources = {{first, before}, {first, after}, {before, first}, {after, first}}
                        [results, info, joined] = testCase.verifyWarning(@() patworks.doe.joinResults( ...
                            start{1}, sources{1}, Conflicts=conflicts), 'patworks:doe:SettingsDiffer');
                        testCase.verifyEqual(results.Yield, (81:87).');
                        testCase.verifyEqual(info.ChangedSettings, plan.RunIDs(2));
                        testCase.verifyEqual(joined.MadeRuns.Temperature, used);
                        testCase.verifyEqual(joined.RunStates, repmat("made", 7, 1));
                    end
                end
            end
            % The full sheet alone, with the old results copied into it.
            after.Yield(1:4) = (81:84).';
            before.Yield = after.Yield;
            [~, info, joined] = testCase.verifyWarning(@() patworks.doe.joinResults(known, after), ...
                'patworks:doe:SettingsDiffer');
            testCase.verifyEqual(info.ChangedSettings, plan.RunIDs(2));
            testCase.verifyEqual(joined.MadeRuns.Temperature, used);
            % A result at the planned setting says so, and is not taken quietly.
            [~, info, joined] = testCase.verifyWarning(@() patworks.doe.joinResults(known, before), ...
                'patworks:doe:SettingsDiffer');
            testCase.verifyEmpty(info.ChangedSettings);
            testCase.verifyEqual(joined.MadeRuns.Temperature, planned);
            testCase.verifyError(@() patworks.doe.joinResults(plan, {first, before}), ...
                'patworks:doe:ResultsConflict');
            [~, ~, joined] = testCase.verifyWarning(@() patworks.doe.joinResults(plan, {first, before}, ...
                Conflicts="last"), 'patworks:doe:SettingsDiffer');
            testCase.verifyEqual(joined.MadeRuns.Temperature, planned);
            % In a short row a setting that the plan knows is no split number.
            file = testCase.write("short.csv", ["RunID,Temperature,Yield,Impurity"; "RUN-000002,57,82"]);
            testCase.verifyError(@() patworks.doe.joinResults(plan, file), 'patworks:doe:ResultColumns');
            [results, ~, joined] = testCase.verifyWarning(@() patworks.doe.joinResults(known, file), ...
                'patworks:doe:SettingsDiffer');
            testCase.verifyEqual(results.Yield(2), 82);
            testCase.verifyEqual(joined.MadeRuns.Temperature, used);
            % A result withdrawn later: "made" in the other sheet is only a copy.
            after.Yield(1:4) = NaN;
            first.State(3) = "withdrawn";
            [results, ~, joined] = testCase.verifyWarning( ...
                @() patworks.doe.joinResults(known, {first, after}), 'patworks:doe:SettingsDiffer');
            testCase.verifyEqual(results.Yield, [81; 82; NaN; 84; 85; 86; 87]);
            testCase.verifyEqual(joined.RunStates(3), "withdrawn");
        end
        function usedSettingsAreReadWithEitherMark(testCase)
            % 57.125 alone could also be 57125; the plan knows which it is.
            plan = processPlan();
            plan.MadeRuns = plan.PhysicalRuns;
            plan.MadeRuns.Temperature(2) = 57.125;
            for text = ["57.125", "57,125"]
                file = testCase.write("results.csv", ["RunID;Temperature;Yield"; "RUN-000002;" + text + ";85,3"]);
                [results, ~, joined] = testCase.verifyWarning(@() patworks.doe.joinResults(plan, file), ...
                    'patworks:doe:SettingsDiffer');
                testCase.verifyEqual(results.Yield(2), 85.3);
                testCase.verifyEqual(joined.MadeRuns, plan.MadeRuns);
            end
        end
        function settingsThatCannotBeUsed(testCase)
            schema = patworks.doe.FactorSchema(["Catalyst", "Dose"], ...
                Types=["categorical", "continuous"], Bounds=[NaN NaN; 0 10], Levels={["A", "B"], []});
            plan = patworks.doe.design(schema, Randomize=false);
            cells = {"C", 5, 'Run RUN-000002, Catalyst: "C" cannot'; ...
                "A", "about 5", 'Run RUN-000002, Dose: "about 5" cannot'; ...
                "A", "1,234", 'Run RUN-000002, Dose: "1,234" cannot'; ...
                "A", datetime(2026, 3, 1), 'Run RUN-000002, Dose: "a value of type datetime" cannot'};
            for k = 1:size(cells, 1)
                source = table(plan.RunIDs(2), cells{k, 1}, cells{k, 2}, 7, ...
                    VariableNames=["RunID", "Catalyst", "Dose", "Yield"]);
                % Without the third output it is only a warning, as before.
                results = testCase.verifyWarning(@() patworks.doe.joinResults(plan, source), ...
                    'patworks:doe:SettingsDiffer');
                testCase.verifyEqual(results.Yield, [NaN; 7; NaN; NaN]);
                testCase.verifyError(@() threeOutputs(plan, source), 'patworks:doe:ResultColumns');
                testCase.verifySubstring(messageOf(@() threeOutputs(plan, source)), cells{k, 3});
            end
        end
        function factorsMayHaveTheNamesOfRoundColumns(testCase)
            % As in version 1.3.0; such a plan cannot get rounds.
            schema = patworks.doe.FactorSchema(["State", "Note"]);
            plan = patworks.doe.design(schema, Randomize=false);
            filled = patworks.doe.planRunSheet(plan);
            filled.Yield = (1:4).';
            [results, info, joined] = testCase.verifyWarningFree(@() patworks.doe.joinResults(plan, filled));
            testCase.verifyEqual(results.Yield, (1:4).');
            testCase.verifyEqual(info.Notes, strings(4, 1));
            testCase.verifyEqual(joined.RunStates, repmat("made", 4, 1));
        end
        function recordOverThreeRounds(testCase)
            % From first runs to the third round, each with its own file.
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            names = ["Temperature", "pH"];
            plan = patworks.doe.addRuns(doetest.processSchema(), ...
                array2table([20 4; 80 8; 50 6], VariableNames=names));
            response = @(runs) runs.Temperature + 10*runs.pH;
            files = strings(1, 0);
            for round = 1:3
                files(end+1) = string(fullfile(folder, "round" + round + ".csv")); %#ok<AGROW>
                sheet = patworks.doe.planRunSheet(plan, Rounds="last");
                sheet.Yield = response(sheet);
                writetable(sheet, files(end));
                [results, info, plan] = testCase.verifyWarningFree(@() patworks.doe.joinResults(plan, files));
                testCase.verifyEqual(results.Yield, response(plan.PhysicalRuns), AbsTol=1e-9);
                testCase.verifyEmpty(info.MissingRunIDs);
                testCase.verifyEqual(plan.RunStates, repmat("made", height(results), 1));
                if round < 3
                    plan = patworks.doe.addRuns(plan, ...
                        array2table([30 5; 60 7] + [round 0], VariableNames=names));
                end
            end
            testCase.verifyEqual(plan.RoundNumber, [1; 1; 1; 2; 2; 3; 3]);
            testCase.verifyEqual(plan.RunStates, repmat("made", 7, 1));
            testCase.verifyEqual(plan.PhysicalRuns.Temperature, [20; 80; 50; 31; 61; 32; 62]);
        end
        function sourcesThatAreNoResultsFile(testCase)
            plan = processPlan();
            file = testCase.write("results.json", "{}");
            for source = {5, "", string(missing), ["a.csv", "b.csv"], "missing.csv", file, {1}}
                testCase.verifyError(@() patworks.doe.joinResults(plan, source{1}), ...
                    'patworks:doe:ResultsFile');
            end
        end
    end
    methods
        function verifyTextsOfAFile(testCase, numbers, delimiter)
            [texts, expected, mark] = numbers{:};
            plan = processPlan();
            rows = plan.RunIDs(1:numel(texts)) + delimiter + """" + texts(:) + """";
            file = testCase.write("results.csv", ["RunID" + delimiter + "Yield"; rows]);
            if isempty(expected)
                testCase.verifyError(@() patworks.doe.joinResults(plan, file), ...
                    'patworks:doe:ResultColumns');
            else
                [results, info] = patworks.doe.joinResults(plan, file);
                complete = [expected(:); NaN(4-numel(expected), 1)];
                testCase.verifyEqual(results.Yield, complete, RelTol=1e-15);
                testCase.verifyEqual(info.DecimalMark, mark);
            end
        end
        function file = write(testCase, name, lines)
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file = string(fullfile(folder, name));
            writeBytes(file, unicode2native(char(strjoin(lines, newline)), 'UTF-8'));
        end
    end
end

function plan = processPlan()
    plan = patworks.doe.design(doetest.processSchema(), Randomize=false);
end

function plan = roundPlan()
    % The four runs of processPlan and a second round of three.
    runs = table([50; 60; 70], [6; 6; 6], VariableNames=["Temperature", "pH"]);
    plan = patworks.doe.addRuns(processPlan(), runs, Randomize=false);
end

function plan = threeOutputs(plan, source)
    [~, ~, plan] = patworks.doe.joinResults(plan, source);
end

function writeBytes(file, bytes)
    descriptor = fopen(file, 'w');
    cleanup = onCleanup(@() fclose(descriptor));
    fwrite(descriptor, bytes, 'uint8');
    clear cleanup
end

function message = messageOf(action)
    message = '';
    try
        action();
    catch problem
        message = problem.message;
    end
end
