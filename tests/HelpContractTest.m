classdef HelpContractTest < matlab.unittest.TestCase
    %HelpContractTest - Public help follows the help contract, and its examples run
    %   Namespaces listed in GatedNamespaces must pass tools/helpContract
    %   (H1 line, Example, See also, every option named) and every Example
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

    methods (TestClassSetup)
        function addPaths(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'tools')));
        end
    end

    methods (Test)
        function gatedHelpFollowsTheContract(testCase, GatedFile)
            report = helpContract();
            row = report(report.File == GatedFile, :);
            testCase.assertEqual(height(row), 1);
            testCase.verifyTrue(row.Passes, sprintf('%s: %s', row.Name, row.Problems));
        end

        function reportCoversEveryNamespace(testCase)
            report = helpContract();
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
            report = helpContract();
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
