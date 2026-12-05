classdef DiscoveryReferenceTest < matlab.unittest.TestCase
    %DiscoveryReferenceTest - Check discovery against the explicit source map
    properties (TestParameter)
        kind = {'estimators','displays','functions'}
    end
    methods (Test, TestTags={'Reference'})
        function resolvesEveryRecordedCallable(testCase,kind)
            testCase.verifyKind(kind);
        end
    end
    methods (Access=private)
        function verifyKind(testCase,kind)
            path = fullfile(fileparts(mfilename('fullpath')), ...
                'fixtures','discovery_reference.json');
            testCase.assumeTrue(isfile(path),'Run tools/reference_discovery.py first.');
            fixture = jsondecode(fileread(path));
            testCase.verifyEqual(fixture.sourceCommit, ...
                'd6e26c5bd5e652722e74d242021f8b327de34599');
            switch kind
                case 'estimators'
                    actual = patworks.utils.allEstimators();
                case 'displays'
                    actual = patworks.utils.allDisplays();
                case 'functions'
                    actual = patworks.utils.allFunctions();
            end
            expected = fixture.(kind);
            testCase.verifySize(actual,[numel(expected) 2]);
            for index = 1:numel(expected)
                testCase.verifyEqual(actual{index,1},expected(index).name);
                testCase.verifyEqual(func2str(actual{index,2}),expected(index).matlab);
                testCase.verifyNotEmpty(which(expected(index).matlab));
            end
            testCase.verifyEqual(numel(fixture.sourceFunctions),63);
            testCase.verifyEqual(string({fixture.sourceDisplays.name}),"Display");
        end
    end
end
