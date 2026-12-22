classdef ExportCoverageTest < matlab.unittest.TestCase
    %ExportCoverageTest - Portable export covers every preprocessing class in both runtimes
    %   Export is a long-term contract: every fitted preprocessing class
    %   is either exported (it has an emitter in exportPlan or
    %   exportRowStage) or listed below as unsupported with its reason, so
    %   a new class without an emitter fails here. Every row operation the
    %   emitters name has a Python and a Java implementation in rowRuntime.
    %   A class or step that cannot be exported raises a clear
    %   patworks:io:* error and writes nothing.
    %
    %   PortableExportRuntimeTest runs the generated verifiers of one
    %   fitted case per exportable class (testSupport.exportCases).
    %
    %   See also PortableExportRuntimeTest, testSupport.exportCases

    properties (Constant)
        % Concrete patworks.preprocessing classes without an exporter, each
        % with the reason. All others are exported (some configurations
        % are refused at export time, e.g. BEADS with Solver="original").
        UnsupportedPreprocessing = ["patworks.preprocessing.PCAImputer", ...
            "The generated code has no trimmed score regression for rows with gaps."]
    end

    properties (Access = private)
        Root string
    end

    methods (TestClassSetup)
        function addProject(testCase)
            testCase.Root = string(fileparts(fileparts(mfilename('fullpath'))));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(testCase.Root));
        end
    end

    methods (Test, TestTags = {'Unit', 'Native', 'IO'})
        function everyPreprocessingClassIsExportedOrListed(testCase)
            classes = ExportCoverageTest.preprocessingClasses(testCase.Root);
            exported = ExportCoverageTest.exportedClasses(testCase.Root);
            unsupported = testCase.UnsupportedPreprocessing(:, 1);
            missing = setdiff(classes, [exported(:); unsupported(:)]);
            testCase.verifyEmpty(missing, "Preprocessing classes with no exporter: add an " + ...
                "emitter (exportPlan/exportRowStage, both runtimes in rowRuntime) and a case in " + ...
                "testSupport.exportCases, or list them in UnsupportedPreprocessing with the reason: " + ...
                strjoin(missing, ", "));
            testCase.verifyEmpty(intersect(unsupported, exported), ...
                "A class is both exported and listed as unsupported.");
            testCase.verifyEmpty(setdiff(unsupported, classes), ...
                "UnsupportedPreprocessing lists classes that no longer exist.");
            testCase.verifyGreaterThan(numel(classes), 50, "Too few preprocessing classes were found.");
        end

        function everyVariableSelectorIsExported(testCase)
            % exportPlan lists the selectors by name, so a new Selector
            % subclass would be refused at export: it must be added there
            % (and to testSupport.exportCases) or the plan generalised.
            selectors = ExportCoverageTest.selectorClasses(testCase.Root);
            exported = ExportCoverageTest.exportedClasses(testCase.Root);
            testCase.verifyGreaterThan(numel(selectors), 5, "Too few selector classes were found.");
            testCase.verifyEmpty(setdiff(selectors, exported), ...
                "Variable selectors with no exporter: add them to the selector case in exportPlan: " + ...
                strjoin(setdiff(selectors, exported), ", "));
        end

        function exportedClassesComeFromCaseLabelsOnly(testCase)
            % A class named only in a message (not a case label) is not
            % counted as exported.
            text = "switch name" + newline + "    case {""patworks.a.One"", ..." + newline + ...
                "            ""patworks.a.Two""}" + newline + "    case ""patworks.a.Three""" + newline + ...
                "    otherwise" + newline + "        error('x', ""patworks.a.Refused is not supported"");" + ...
                newline + "end";
            testCase.verifyEqual(ExportCoverageTest.caseLabelClasses(text), ...
                ["patworks.a.One"; "patworks.a.Three"; "patworks.a.Two"]);
        end

        function everyExportedClassExists(testCase)
            % The names in the exporters are real, concrete classes.
            for name = ExportCoverageTest.exportedClasses(testCase.Root).'
                info = meta.class.fromName(name);
                testCase.verifyNotEmpty(info, name + " is named by the exporter but does not exist.");
                if ~isempty(info)
                    testCase.verifyFalse(info.Abstract, name + " is abstract.");
                end
            end
        end

        function everyRowOperationHasPythonAndJava(testCase)
            io = fullfile(testCase.Root, "+patworks", "+io", "+internal");
            emitted = string(fileread(fullfile(io, "exportRowStage.m")));
            ops = regexp(emitted, 'op = "(\w+)"', 'tokens');
            ops = reshape(unique([reshape(string(cellfun(@(t) t{1}, ops, 'UniformOutput', false)), 1, []), ...
                "kernel"]), 1, []);
            testCase.verifySubstring(string(fileread(fullfile(io, "exportSVM.m"))), ...
                "'Offset',""kernel""");
            runtime = string(fileread(fullfile(io, "rowRuntime.m")));
            lines = splitlines(runtime);
            for op = ops
                quoted = """""" + op + """""";   % the operation name as it appears in the source
                python = contains(runtime, "op == " + quoted) || ...
                    any(contains(lines, "op in (") & contains(lines, quoted));
                java = contains(runtime, "case " + quoted);
                testCase.verifyTrue(python, "Row operation " + op + " has no Python implementation.");
                testCase.verifyTrue(java, "Row operation " + op + " has no Java implementation.");
            end
            testCase.verifyGreaterThan(numel(ops), 30, "Too few row operations were found.");
        end

        function unsupportedModelsRaiseAnIOError(testCase)
            folder = string(testCase.applyFixture( ...
                matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            k = (1:20)';
            x = [sin(k/3), cos(k/4), k/20];
            y = x*[1; 2; 3];
            robust = fit(patworks.regression.HuberPLS(NumComponents=2), x, y);
            file = fullfile(folder, "model.py");
            testCase.verifyError(@() patworks.io.exportModel(robust, file), 'patworks:io:UnsupportedExport');
            piped = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.regression.HuberPLS(NumComponents=2)}), x, y);
            testCase.verifyError(@() patworks.io.exportBundle(piped, fullfile(folder, "bundle"), x(1, :)), ...
                'patworks:io:UnsupportedExport');
            testCase.verifyError(@() patworks.io.exportModel(table(x), file), 'patworks:io:UnsupportedExport');
            try
                patworks.io.exportModel(piped, file);
                testCase.verifyFail("An unsupported step was exported.");
            catch problem
                testCase.verifyEqual(string(problem.identifier), "patworks:io:UnsupportedExport");
                testCase.verifySubstring(string(problem.message), "patworks.regression.HuberPLS");
            end
            testCase.verifyFalse(isfile(file));
            testCase.verifyFalse(isfolder(fullfile(folder, "bundle")));
        end
    end

    methods (Static)
        function names = preprocessingClasses(root)
            % Concrete classes of +patworks/+preprocessing (functions and
            % abstract bases excluded).
            listing = dir(fullfile(root, "+patworks", "+preprocessing", "*.m"));
            names = strings(0, 1);
            for k = 1:numel(listing)
                name = "patworks.preprocessing." + erase(string(listing(k).name), ".m");
                info = meta.class.fromName(name);
                if ~isempty(info) && ~info.Abstract
                    names(end + 1, 1) = name; %#ok<AGROW>
                end
            end
        end

        function names = selectorClasses(root)
            % Concrete subclasses of patworks.featureSelection.internal.Selector.
            listing = dir(fullfile(root, "+patworks", "+featureSelection", "*.m"));
            names = strings(0, 1);
            for k = 1:numel(listing)
                name = "patworks.featureSelection." + erase(string(listing(k).name), ".m");
                info = meta.class.fromName(name);
                if ~isempty(info) && ~info.Abstract && ...
                        any(string(superclasses(char(name))) == "patworks.featureSelection.internal.Selector")
                    names(end + 1, 1) = name; %#ok<AGROW>
                end
            end
        end

        function names = exportedClasses(root)
            % Every class a case label of the export plan names: steps it
            % maps itself and the row stages of exportRowStage.
            io = fullfile(root, "+patworks", "+io", "+internal");
            text = string(fileread(fullfile(io, "exportPlan.m"))) + newline + ...
                string(fileread(fullfile(io, "exportRowStage.m")));
            names = ExportCoverageTest.caseLabelClasses(text);
        end

        function names = caseLabelClasses(text)
            % patworks.* names inside case labels (a quoted name or a
            % brace list, which may continue over several lines).
            labels = regexp(text, 'case\s*(\{[^}]*\}|"[^"]*")', 'match');
            tokens = regexp(strjoin(string(labels), " "), '"(patworks\.[\w.]+)"', 'tokens');
            names = unique(string(cellfun(@(t) t{1}, tokens, 'UniformOutput', false)));
            names = names(:);
        end
    end
end
