classdef HelpContractTest < matlab.unittest.TestCase
    %HelpContractTest - Public help follows the help contract, and its examples run
    %   Namespaces listed in GatedNamespaces must pass tools/helpContract
    %   (H1 line, Example, See also, every option named, literal defaults
    %   stated, References in the method namespaces) and every Example
    %   block in them must run headless. Other namespaces are reported in
    %   artifacts/help-contract.txt without failing. Add a namespace to the
    %   gate when its help has been rewritten (docs/design/HELP_PLAN.md);
    %   "patworks" gates the root files (SpectralData, Pipeline, ...).

    properties (Constant)
        GatedNamespaces = ["patworks" "adaptation" "app" "augmentation" "classification" "compose" "datasets" "decomposition" "detection" "diagnostics" "doe" "explain" "featureSelection" "inspector" "io" "metrics" "modelSelection" "monitoring" "multiway" "outliers" "plot" "plotting" "preprocessing" "regression" "report" "utils" "validation"]
    end

    properties (TestParameter)
        GatedFile = HelpContractTest.gatedFiles()
    end

    properties (Access = private)
        % helpContract() of the repository, read once per class: it parses
        % every public file (about 2 s), and the 780 parameterized cases
        % each need one row of the same read-only table.
        Report table
    end

    methods (TestClassSetup)
        function addPathsAndReadHelp(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'tools')));
            % One method, so the tools path is in place before the read.
            testCase.Report = helpContract();
        end
    end

    methods (Test)
        function gatedHelpFollowsTheContract(testCase, GatedFile)
            report = testCase.Report;
            row = report(report.File == GatedFile, :);
            testCase.assertEqual(height(row), 1);
            testCase.verifyTrue(row.Passes, sprintf('%s: %s', row.Name, row.Problems));
        end

        function contractFlagsMissingReferencesAndDefaults(testCase)
            % A synthetic repository: one method file without a citation
            % and with an option whose default its entry does not state,
            % and one cited file that states its defaults.
            fixture = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            folder = fullfile(fixture.Folder, '+patworks', '+preprocessing');
            mkdir(folder);
            common = ["    %   Example:"; "    %       y = 1;"; "    %"; "    %   See also SNV"];
            writelines(["function y = uncitedStep(options)"; ...
                "    %uncitedStep - Do something"; ...
                "    %   Options:"; ...
                "    %       Alpha - smoothing weight"; ...
                "    %       Beta  - order (2)"; ...
                "    %"; common; ...
                "    arguments"; ...
                "        options.Alpha (1,1) double = 0.5"; ...
                "        options.Beta (1,1) double = 2"; ...
                "    end"; ...
                "    y = options.Alpha + options.Beta;"; ...
                "end"], fullfile(folder, 'uncitedStep.m'));
            writelines(["function y = citedStep(options)"; ...
                "    %citedStep - Do something published"; ...
                "    %   Options:"; ...
                "    %       Alpha - smoothing weight (default 0.5)"; ...
                "    %       Mode  - ""fast"" or ""slow"" (""fast"")"; ...
                "    %"; ...
                "    %   References:"; ...
                "    %       Doe, J. (1999). A method. J. Methods 1, 1-2."; ...
                "    %"; common; ...
                "    arguments"; ...
                "        options.Alpha (1,1) double = 0.5"; ...
                "        options.Mode {mustBeMember(options.Mode, [""fast"" ""slow""])} = ""fast"""; ...
                "    end"; ...
                "    y = options.Alpha;"; ...
                "end"], fullfile(folder, 'citedStep.m'));
            report = helpContract(string(fixture.Folder));
            uncited = report(report.Name == "patworks.preprocessing.uncitedStep", :);
            cited = report(report.Name == "patworks.preprocessing.citedStep", :);
            testCase.assertEqual([height(uncited) height(cited)], [1 1]);
            testCase.verifySubstring(char(uncited.Problems), 'References');
            testCase.verifySubstring(char(uncited.Problems), 'Defaults: Alpha');
            testCase.verifyFalse(contains(uncited.Problems, "Beta"));
            testCase.verifyTrue(cited.Passes, char(cited.Problems));
        end

        function reportCoversEveryNamespace(testCase)
            report = testCase.Report;
            testCase.verifyGreaterThan(height(report), 200);
            summary = groupsummary(report, "Namespace", "sum", "Passes");
            root = fileparts(fileparts(mfilename('fullpath')));
            folder = fullfile(root, 'artifacts');
            if ~isfolder(folder)
                mkdir(folder);
            end
            lines = compose("%-18s %3d / %3d pass", summary.Namespace, ...
                summary.sum_Passes, summary.GroupCount);
            writelines(["Help contract (docs/design/HELP_PLAN.md)"; lines; ""; ...
                compose("%s: %s", report.Name(~report.Passes), report.Problems(~report.Passes))], ...
                fullfile(folder, 'help-contract.txt'));
        end
    end

    methods (Test, TestTags = {'Graphics', 'HelpExamples'})
        function gatedExampleRuns(testCase, GatedFile)
            report = testCase.Report;
            code = report.Example(report.File == GatedFile);
            testCase.assumeNotEmpty(char(code), 'No example to run.');
            if contains(code, "% Requires: Statistics")
                % Licensed is not enough: CI keeps optional toolboxes off the path.
                testCase.assumeTrue(patworks.compose.MatlabEstimator.isAvailable(), ...
                    'Example needs Statistics and Machine Learning Toolbox on the path.');
            end
            before = findall(groot, 'Type', 'figure');
            visible = get(groot, 'DefaultFigureVisible');
            set(groot, 'DefaultFigureVisible', 'off');
            testCase.addTeardown(@() set(groot, 'DefaultFigureVisible', visible));
            testCase.addTeardown(@() delete(setdiff(findall(groot, 'Type', 'figure'), before)));
            runExample(code);
        end
    end

    methods (Static)
        function files = gatedFiles()
            root = fileparts(fileparts(mfilename('fullpath')));
            paths = strings(0, 1);
            for ns = HelpContractTest.GatedNamespaces
                if ns == "patworks"
                    % Root classes and functions (helpContract's "patworks" namespace).
                    listing = dir(fullfile(root, '+patworks', '*.m'));
                    listing = listing(~strcmp({listing.name}, 'Contents.m'));
                else
                    listing = dir(fullfile(root, '+patworks', "+" + ns, '*.m'));
                end
                paths = [paths; string(fullfile({listing.folder}, {listing.name})).']; %#ok<AGROW>
            end
            names = matlab.lang.makeValidName(erase(paths, [root filesep]));
            files = cell2struct(cellstr(paths), cellstr(names), 1);
        end
    end
end

function runExample(code)
    % Runs in its own workspace so example variables do not leak.
    evalc(char(code));
end
