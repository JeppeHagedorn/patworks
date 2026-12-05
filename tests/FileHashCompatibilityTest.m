classdef FileHashCompatibilityTest < matlab.unittest.TestCase
    %FileHashCompatibilityTest - Check file SHA256 without a Java dependency
    properties (TestParameter)
        backend=struct('automatic',"auto",'portable',"matlab");
        vector=struct( ...
            'empty',struct('Bytes',uint8([]),'Hash',"e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"), ...
            'abc',struct('Bytes',uint8('abc'),'Hash',"ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"), ...
            'binary',struct('Bytes',uint8(0:255),'Hash',"40aff2e9d2d8922e47afd4648e6967497158785fbd1da870e7110266bf944880"), ...
            'nist56',struct('Bytes',uint8('abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq'), ...
                'Hash',"248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1"), ...
            'padding55',struct('Bytes',repmat(uint8('a'),1,55),'Hash',"9f4390f8d30c2dd92ec9f095b65e2b9ae9b0a925a5258e241c9f1e910f734318"), ...
            'block64',struct('Bytes',repmat(uint8('a'),1,64),'Hash',"ffe054fe7ae0cb6dc65c3af9b61d5209f439851db43d0ba5997337df154668eb"), ...
            'block65',struct('Bytes',repmat(uint8('a'),1,65),'Hash',"635361c48bb9eab14198e76ea8ab7f1a41685d6ad62aa9146d301d4f17eb0ae0"), ...
            'odd1003',struct('Bytes',uint8(mod(17*(0:1002)+3,256)), ...
                'Hash',"22a0d20e0a9e68f0193a7070624df4d5aec6adb3f2bafdbf61c3d1b88cd012f8"));
    end
    methods (TestClassSetup)
        function source(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test)
        function knownVectorsMatchPinnedIndependentHashes(testCase,backend,vector)
            file=writeBytes(testCase,vector.Bytes);
            actual=patworks.internal.handoffFileHash(file,Backend=backend);
            testCase.verifyEqual(actual,vector.Hash);
            testCase.verifyClass(actual,'string');
            testCase.verifySize(actual,[1 1]);
        end
        function chunkBoundaryAndOddTailMatchPinnedHash(testCase,backend)
            file=writeBytes(testCase,uint8(mod(0:1048594,256)));
            actual=patworks.internal.handoffFileHash(file,Backend=backend);
            testCase.verifyEqual(actual,"774b4a563d8582eb8bcad73ace9a018724122f73340b26ea7067b8590a508b53");
        end
        function hashingPreservesCallerAndClosesItsFiles(testCase,backend)
            file=writeBytes(testCase,uint8(0:255));
            beforePath=path;beforeRng=rng;beforeFiles=openedFiles;
            actual=patworks.internal.handoffFileHash(file,Backend=backend);
            afterFiles=openedFiles;
            testCase.verifyEqual(actual,"40aff2e9d2d8922e47afd4648e6967497158785fbd1da870e7110266bf944880");
            testCase.verifyEqual(path,beforePath);
            testCase.verifyEqual(rng,beforeRng);
            testCase.verifyEqual(afterFiles,beforeFiles);
            testCase.verifyWarningFree(@()delete(file));
            testCase.verifyFalse(isfile(file));
        end
        function missingFilesHaveTheExistingReadError(testCase,backend)
            folder=testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file=fullfile(folder,'missing.bin');
            testCase.verifyError(@()patworks.internal.handoffFileHash(file,Backend=backend), ...
                'patworks:integration:FileRead');
        end
        function portableBackendReportsItsActualSelection(testCase)
            file=writeBytes(testCase,uint8('abc'));
            [~,selectedBackend]=patworks.internal.handoffFileHash(file,Backend="matlab");
            testCase.verifyEqual(selectedBackend,"matlab");
        end
    end
    methods (Test, TestTags = {'Windows'})
        function windowsDotnetBackendIsExplicitAndByteExact(testCase)
            testCase.assumeTrue(ispc);
            file=writeBytes(testCase,uint8(0:255));
            [actual,selectedBackend]=patworks.internal.handoffFileHash(file,Backend="dotnet");
            testCase.verifyEqual(actual,"40aff2e9d2d8922e47afd4648e6967497158785fbd1da870e7110266bf944880");
            testCase.verifyEqual(selectedBackend,"dotnet");
        end
    end
end
function file=writeBytes(testCase,bytes)
    folder=testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
    file=fullfile(folder,'hash space æøå.bin');
    descriptor=fopen(file,'wb');
    assert(descriptor>=0,'patworks:test:HashFixture','Cannot create hash fixture.');
    cleanup=onCleanup(@()fclose(descriptor)); %#ok<NASGU>
    count=fwrite(descriptor,bytes,'uint8');
    assert(count==numel(bytes),'patworks:test:HashFixture','The hash fixture write was incomplete.');
end
