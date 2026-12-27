classdef DOEJoinResultsTest < matlab.unittest.TestCase
    %DOEJoinResultsTest - Check that measured results are never misread
    properties (TestParameter)
        % Texts in the result column, whether semicolons separate the
        % columns, the numbers expected (empty: refused) and the mark.
        numbers = struct( ...
            'points', {{["85.3" "78"], false, [85.3 78], "point"}}, ...
            'commas', {{["85,3" "78"], false, [85.3 78], "comma"}}, ...
            'unclearComma', {{"1,234", false, [], ""}}, ...
            'unclearCommaSemicolon', {{"1,234", true, 1.234, "comma"}}, ...
            'commaSettled', {{["1,234" "85,3"], false, [1.234 85.3], "comma"}}, ...
            'commaAgainstPoint', {{["1,234" "85.3"], false, [], ""}}, ...
            'pointAgainstComma', {{["1.234" "85,3"], true, [], ""}}, ...
            'pointAlone', {{"1.234", false, 1.234, "unknown"}}, ...
            'pointSettled', {{["1.234" "85.3"], false, [1.234 85.3], "point"}}, ...
            'leadingZero', {{"0,123", false, 0.123, "comma"}}, ...
            'fourDigits', {{"1234,5", false, 1234.5, "comma"}}, ...
            'pointThousands', {{"1.234,5", true, 1234.5, "comma"}}, ...
            'commaThousands', {{"1,234.5", false, 1234.5, "point"}}, ...
            'bothMarks', {{["85.3" "85,3"], false, [85.3 85.3], "mixed"}}, ...
            'bothMarksUnclear', {{["85.3" "85,3" "1,234"], false, [], ""}}, ...
            'notAvailable', {{"n/a", false, [], ""}}, ...
            'twoThousands', {{"1,234,567", false, [], ""}}, ...
            'exponent', {{["-1,5e-3" ""], false, [-0.0015 NaN], "comma"}}, ...
            'pointAloneSemicolon', {{"1.234", true, [], ""}}, ...
            'wholeNumbers', {{["12" "+3" "-4" "1e3"], false, [12 3 -4 1000], "unknown"}}, ...
            'missingNumber', {{["NaN" " " "7.5"], false, [NaN NaN 7.5], "point"}}, ...
            'belowLimit', {{"<0.05", false, [], ""}}, ...
            'percent', {{"12 %", false, [], ""}}, ...
            'blankThousands', {{"1 234,5", true, [], ""}}, ...
            'date', {{"01-03-2026", true, [], ""}}, ...
            'infinite', {{"1e999", false, [], ""}}, ...
            'infinity', {{"Inf", false, [], ""}}, ...
            'unfinished', {{"85,", false, [], ""}})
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
            [texts, semicolon, expected, mark] = numbers{:};
            plan = processPlan();
            delimiter = ",";
            if semicolon
                delimiter = ";";
            end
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
        function readsTheTextsOfATable(testCase, numbers)
            [texts, semicolon, expected, mark] = numbers{:};
            testCase.assumeFalse(semicolon, 'A table has no semicolons.');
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
