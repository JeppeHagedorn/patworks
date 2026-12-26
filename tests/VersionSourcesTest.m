classdef VersionSourcesTest < matlab.unittest.TestCase
    %VersionSourcesTest - Every text that states the version states the same one
    %   The texts are listed in tests/fixtures/version_sources.json, which
    %   tests/python/test_version_sources.py reads too. A failure about a
    %   missing text means that a sentence was reworded: change its pattern
    %   there. The list of places to edit for a release is in
    %   .claude/skills/patworks-dev/references/release-checklist.md.

    methods (TestClassSetup)
        function addProject(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function everySourceHasOneVersion(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            list = jsondecode(fileread(fullfile(root, 'tests', 'fixtures', 'version_sources.json')));
            expected = patworks.version;
            testCase.assertMatches(expected, "^\d+\.\d+\.\d+$");
            for source = reshape(list.sources, 1, [])
                pattern = strrep(source.pattern, 'VERSION', '(\d+\.\d+\.\d+)');
                found = regexp(fileread(fullfile(root, source.file)), pattern, ...
                    'tokens', 'once', 'lineanchors');
                testCase.verifyNotEmpty(found, sprintf( ...
                    '%s no longer has a text that matches %s', source.file, source.pattern));
                if ~isempty(found)
                    testCase.verifyEqual(string(found{1}), expected, sprintf( ...
                        '%s (%s) states another version than +patworks/Contents.m', ...
                        source.file, source.pattern));
                end
            end
        end
    end
end
