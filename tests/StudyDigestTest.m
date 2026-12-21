classdef StudyDigestTest < matlab.unittest.TestCase
    %StudyDigestTest - Study byte digests agree across hash backends
    %   Expected values are hashlib.sha256(b).hexdigest() for each vector.
    %   Every backend this host has is checked without assumptions, so no
    %   case is skipped in the base profile: the portable MATLAB
    %   implementation always, Java with a JVM, and .NET on Windows (where
    %   it must work and is the automatic choice, see the Windows-tagged
    %   case) or wherever else MATLAB can call it (.NET on Linux and macOS
    %   is optional, so there it is used only when explicitly requested).
    properties (TestParameter)
        backend = struct('automatic', "auto", 'portable', "matlab");
        vector = struct( ...
            'empty', struct('Bytes', uint8([]), 'Hash', "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"), ...
            'abc', struct('Bytes', uint8('abc'), 'Hash', "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"), ...
            'binary', struct('Bytes', uint8(0:255), 'Hash', "40aff2e9d2d8922e47afd4648e6967497158785fbd1da870e7110266bf944880"), ...
            'odd1003', struct('Bytes', uint8(mod(17*(0:1002)+3, 256)), ...
                'Hash', "22a0d20e0a9e68f0193a7070624df4d5aec6adb3f2bafdbf61c3d1b88cd012f8"));
    end
    methods (TestClassSetup)
        function source(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test)
        function knownVectorsMatchInEitherOrientation(testCase, backend, vector)
            bytes = vector.Bytes;
            testCase.verifyEqual(patworks.app.internal.studyHash(bytes, Backend=backend), vector.Hash);
            testCase.verifyEqual(patworks.app.internal.studyHash(bytes.', Backend=backend), vector.Hash);
        end
        function knownVectorsMatchOnEveryAvailableRuntime(testCase, vector)
            for name = availableBackends()
                bytes = vector.Bytes;
                [actual, selected] = patworks.app.internal.studyHash(bytes, Backend=name);
                testCase.verifyEqual(actual, vector.Hash, "Backend " + name);
                testCase.verifyEqual(selected, name);
                testCase.verifyEqual(patworks.app.internal.studyHash(bytes.', Backend=name), vector.Hash, ...
                    "Backend " + name + ", column");
            end
        end
        function automaticSelectionNeedsNoOption(testCase)
            [actual, selected] = patworks.app.internal.studyHash(uint8('abc'));
            testCase.verifyEqual(actual, "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad");
            testCase.verifyClass(actual, 'string');
            testCase.verifySize(actual, [1 1]);
            testCase.verifyTrue(ismember(selected, ["dotnet", "java", "matlab"]));
        end
        function availableBackendsAgreeOnLongInput(testCase)
            % A long input with an odd tail, hashed by every backend present.
            bytes = uint8(mod(31*(0:300000)+7, 256));
            expected = "71c452b74fad741c44f28c3a993b2b82ac69425dd11f72e8f9ecad2272247b20";
            names = availableBackends();
            testCase.verifyTrue(ismember("matlab", names));
            for name = names
                [actual, selected] = patworks.app.internal.studyHash(bytes, Backend=name);
                testCase.verifyEqual(actual, expected, "Backend " + name);
                testCase.verifyEqual(selected, name);
            end
        end
        function explicitBackendHashesOrRaisesDedicatedError(testCase)
            % An explicit runtime either gives the right digest or, where the
            % host lacks it, raises the dedicated error, never another one.
            expected = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad";
            for name = ["dotnet", "java"]
                try
                    [actual, selected] = patworks.app.internal.studyHash(uint8('abc'), Backend=name);
                catch problem
                    testCase.verifyEqual(string(problem.identifier), "patworks:io:HashBackendUnavailable", ...
                        "Backend " + name);
                    continue
                end
                testCase.verifyEqual(actual, expected, "Backend " + name);
                testCase.verifyEqual(selected, name);
            end
            testCase.verifyEqual(patworks.app.internal.studyHash(uint8('abc')), expected);
        end
    end
    methods (Test, TestTags = {'Windows'})
        function windowsUsesDotnetAutomatically(testCase)
            testCase.assumeTrue(ispc);
            [actual, selected] = patworks.app.internal.studyHash(uint8(0:255));
            testCase.verifyEqual(actual, "40aff2e9d2d8922e47afd4648e6967497158785fbd1da870e7110266bf944880");
            testCase.verifyEqual(selected, "dotnet");
        end
    end
end

function names = availableBackends()
    % The runtimes this host offers, in automatic-selection order. On
    % Windows .NET is required (a failure there fails the test); elsewhere
    % it is included when MATLAB can call it.
    names = "matlab";
    if usejava('jvm'), names = ["java", names]; end
    if ispc || dotnetCallable(), names = ["dotnet", names]; end
end

function tf = dotnetCallable()
    try
        patworks.app.internal.studyHash(uint8([]), Backend="dotnet");
        tf = true;
    catch
        tf = false;
    end
end
