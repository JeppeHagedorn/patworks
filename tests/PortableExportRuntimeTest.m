classdef PortableExportRuntimeTest < matlab.unittest.TestCase
    %PortableExportRuntimeTest - The generated Python and Java verifiers agree with MATLAB
    %   Writes one bundle per case of testSupport.exportCases (every
    %   exportable class at least once: preprocessing operators, variable
    %   selectors, PLS/PCA/PCR with T2, Q and leverage flags, MLR, SVR,
    %   LS-SVM, SVM-DA and full raw-spectrum pipelines) into a temporary
    %   folder and EXECUTES each bundle's generated verify.py with Python 3
    %   and its Verify.java with a JDK (javac, then java) through
    %   tools/verifyExportBundles.py. Every reference row must match the
    %   MATLAB outputs within the bundle's tolerance (1e-10 absolute plus
    %   1e-10 relative) and every expected header rejection must occur. A
    %   corrupted copy of one reference must make both verifiers fail.
    %
    %   The runtimes are feature-tested. Without Python 3 or a JDK the
    %   test is skipped locally, but on GitHub Actions (GITHUB_ACTIONS=true)
    %   a missing runtime fails it, so the gate cannot pass silently.
    %   PATWORKS_PYTHON (an interpreter) and PATWORKS_JAVA_HOME (a JDK
    %   folder) choose them explicitly; otherwise JAVA_HOME, then python3,
    %   python, javac and java on the system path. PATworks itself does not
    %   need either: export only writes source text.
    %
    %   See also ExportCoverageTest, testSupport.exportCases,
    %   patworks.io.exportBundle

    properties (Access = private)
        Root string
        Python string = ""
        Javac string = ""
        Java string = ""
        Folder string
        Cases struct
    end

    methods (TestClassSetup)
        function findRuntimesAndWriteBundles(testCase)
            testCase.Root = string(fileparts(fileparts(mfilename('fullpath'))));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(testCase.Root));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(testCase.Root, "tests")));
            [testCase.Python, pythonNote] = PortableExportRuntimeTest.findPython();
            [testCase.Javac, testCase.Java, javaNote] = PortableExportRuntimeTest.findJDK();
            missing = [pythonNote, javaNote];
            missing = missing(strlength(missing) > 0);
            if ~isempty(missing)
                message = "Export verification needs Python 3 and a JDK: " + strjoin(missing, "; ");
                if strcmpi(getenv("GITHUB_ACTIONS"), "true")
                    testCase.assertFail(message + " (required on CI; see .github/workflows/matlab.yml).");
                end
                testCase.assumeFail(message);
            end
            scratch = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            testCase.Folder = fullfile(string(scratch.Folder), "bundles");
            mkdir(testCase.Folder);
            testCase.Cases = testSupport.exportCases();
            for k = 1:numel(testCase.Cases)
                c = testCase.Cases(k);
                patworks.io.exportBundle(c.Model, fullfile(testCase.Folder, c.Name), c.Probes, c.Options{:});
            end
        end
    end

    methods (Test, TestTags = {'Integration', 'IO'})
        function casesCoverEveryExportableClass(testCase)
            covered = unique([testCase.Cases.Classes]);
            exported = ExportCoverageTest.exportedClasses(testCase.Root);
            testCase.verifyEmpty(setdiff(exported, covered), ...
                "Add a case to testSupport.exportCases for: " + ...
                strjoin(setdiff(exported, covered), ", "));
            testCase.verifyTrue(any(covered == "patworks.Pipeline"));
            withDomain = arrayfun(@(c) any(strcmp(c.Options(1:2:end), 'CalibrationX')), testCase.Cases);
            domainModels = unique([testCase.Cases(withDomain).Classes]);
            testCase.verifyEmpty(setdiff(["patworks.regression.PLS", "patworks.regression.PCR", ...
                "patworks.decomposition.PCA"], domainModels), ...
                "Every latent model needs a case with calibration diagnostics.");
        end

        function generatedPythonMatchesMatlab(testCase)
            [status, output] = testCase.runVerifiers(testCase.Folder, ...
                "--python " + PortableExportRuntimeTest.quote(testCase.Python));
            testCase.verifyEqual(status, 0, "Python verifiers failed:" + newline + output);
            testCase.verifyAllBundlesPassed(output, "python");
        end

        function generatedJavaMatchesMatlab(testCase)
            [status, output] = testCase.runVerifiers(testCase.Folder, ...
                "--javac " + PortableExportRuntimeTest.quote(testCase.Javac) + ...
                " --java " + PortableExportRuntimeTest.quote(testCase.Java));
            testCase.verifyEqual(status, 0, "Java verifiers failed:" + newline + output);
            testCase.verifyAllBundlesPassed(output, "java");
        end

        function corruptedReferenceFailsBothVerifiers(testCase)
            % A control: shift one MATLAB output of a copied bundle by far
            % more than the tolerance; both verifiers must reject it.
            source = fullfile(testCase.Folder, "RawPLS");
            copy = fullfile(fileparts(testCase.Folder), "corrupted");
            testCase.assertTrue(copyfile(source, copy));
            manifest = jsondecode(fileread(fullfile(copy, "manifest.json")));
            file = fullfile(copy, "reference.tsv");
            lines = splitlines(string(fileread(file)));
            lines = lines(strlength(lines) > 0);
            values = split(lines(5), char(9));
            target = manifest.NumFeaturesIn + 1;   % the first model output of the first row
            values(target) = compose("%.17g", 1.001*str2double(values(target)) + 1e-3);
            lines(5) = join(values, char(9));
            fid = fopen(file, 'w');
            testCase.assertGreaterThan(fid, 0);
            fprintf(fid, '%s\n', lines);
            fclose(fid);
            [status, output] = testCase.runVerifiers(copy, "--expect-failure" + ...
                " --python " + PortableExportRuntimeTest.quote(testCase.Python) + ...
                " --javac " + PortableExportRuntimeTest.quote(testCase.Javac) + ...
                " --java " + PortableExportRuntimeTest.quote(testCase.Java));
            testCase.verifyEqual(status, 0, "A corrupted reference was accepted:" + newline + output);
            testCase.verifySubstring(output, "OK corrupted python");
            testCase.verifySubstring(output, "OK corrupted java");
        end

        function pythonReportsOverflowAsValueError(testCase)
            % 10^400 overflows: Python raises OverflowError where Java's
            % Math.pow gives Infinity (then IllegalArgumentException). The
            % generated Python must raise its documented ValueError.
            X = [0.1 0.2 0.3; 0.4 0.5 0.6];
            model = fit(patworks.preprocessing.IntensityConverter( ...
                InputUnit="absorbance", OutputUnit="transmittance"), X);
            base = fullfile(fileparts(testCase.Folder), "overflow");
            mkdir(base);
            mkdir(fullfile(base, "module"));
            module = fullfile(base, "module", "to_transmittance.py");
            info = patworks.io.exportModel(model, module);
            runner = fullfile(base, "run_overflow.py");
            fid = fopen(runner, 'w');
            testCase.assertGreaterThan(fid, 0);
            fprintf(fid, '%s\n', ...
                "import importlib.util, sys", ...
                "spec = importlib.util.spec_from_file_location('m', sys.argv[1])", ...
                "m = importlib.util.module_from_spec(spec)", ...
                "spec.loader.exec_module(m)", ...
                "f = getattr(m, sys.argv[2])", ...
                "print('FINITE', f([0.0, 1.0, 2.0]))", ...
                "try:", ...
                "    f([0.0, -400.0, 1.0])", ...
                "    print('ACCEPTED')", ...
                "except ValueError as e:", ...
                "    print('VALUEERROR', e)");
            fclose(fid);
            command = PortableExportRuntimeTest.quote(testCase.Python) + " -I -B " + ...
                PortableExportRuntimeTest.quote(runner) + " " + ...
                PortableExportRuntimeTest.quote(module) + " " + info.Operation;
            [status, output] = system(char(command));
            output = string(output);
            testCase.verifyEqual(status, 0, output);
            testCase.verifySubstring(output, "FINITE");
            testCase.verifySubstring(output, "VALUEERROR Nonfinite input or intermediate result");
        end
    end

    methods (Access = private)
        function [status, output] = runVerifiers(testCase, folder, runtimeArguments)
            driver = fullfile(testCase.Root, "tools", "verifyExportBundles.py");
            command = PortableExportRuntimeTest.quote(testCase.Python) + " -I -B " + ...
                PortableExportRuntimeTest.quote(driver) + " " + runtimeArguments + ...
                " --strip-library-path " + PortableExportRuntimeTest.quote(string(matlabroot)) + ...
                " " + PortableExportRuntimeTest.quote(folder);
            [status, output] = system(char(command));
            output = string(output);
        end

        function verifyAllBundlesPassed(testCase, output, language)
            for name = [testCase.Cases.Name]
                testCase.verifySubstring(output, "OK " + name + " " + language, ...
                    name + " (" + language + ") did not report a pass.");
            end
        end
    end

    methods (Static, Access = private)
        function [python, note] = findPython()
            python = "";
            note = "";
            candidates = [string(getenv("PATWORKS_PYTHON")), "python3", "python"];
            for candidate = candidates(strlength(candidates) > 0)
                [status, output] = system(char(PortableExportRuntimeTest.quote(candidate) + " --version"));
                if status == 0 && startsWith(strtrim(string(output)), "Python 3")
                    python = candidate;
                    return
                end
            end
            note = "no Python 3 interpreter (set PATWORKS_PYTHON or put python3 on the path)";
        end

        function [javac, java, note] = findJDK()
            javac = "";
            java = "";
            note = "";
            suffix = "";
            if ispc
                suffix = ".exe";
            end
            candidates = strings(1, 0);
            for home = [string(getenv("PATWORKS_JAVA_HOME")), string(getenv("JAVA_HOME"))]
                if strlength(home) > 0
                    candidates(end + 1) = string(fullfile(home, "bin", "javac" + suffix)); %#ok<AGROW>
                end
            end
            candidates(end + 1) = "javac";
            for candidate = candidates
                [status, ~] = system(char(PortableExportRuntimeTest.quote(candidate) + " -version"));
                if status == 0
                    javac = candidate;
                    java = "java";
                    if candidate ~= "javac"
                        java = fullfile(fileparts(candidate), "java" + suffix);
                    end
                    return
                end
            end
            note = "no JDK with javac (set PATWORKS_JAVA_HOME or JAVA_HOME, or put javac on the path)";
        end

        function text = quote(text)
            % Quote a path for the shell only when it needs it: cmd.exe
            % strips the outer quotes of a command that starts with one.
            text = string(text);
            if contains(text, " ")
                text = """" + text + """";
            end
        end
    end
end
