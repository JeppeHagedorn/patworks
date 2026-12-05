classdef DemoSmokeTest < matlab.unittest.TestCase
    %DemoSmokeTest - Every public demo runs headless and returns its result
    %   Runs each demo in demoSupport.registeredDemos with Visible="off"
    %   and no pauses and checks that it returns a struct; figures it
    %   creates are closed afterwards. Demo-specific numbers are
    %   tested elsewhere; this class only guards against demos that no
    %   longer run after an API change.

    properties (TestParameter)
        Demo = DemoSmokeTest.demoNames()
    end

    methods (TestClassSetup)
        function addPaths(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'examples')));
        end
    end

    methods (Test, TestTags = {'Graphics', 'Demos'})
        function demoRunsHeadless(testCase, Demo)
            before = findall(groot, 'Type', 'figure');
            testCase.addTeardown(@() delete(setdiff(findall(groot, 'Type', 'figure'), before)));
            result = feval(Demo, Visible="off", PauseBetweenSteps=false);
            testCase.verifyTrue(isstruct(result) || isobject(result), ...
                sprintf('%s should return its result.', Demo));
        end
    end

    methods (Static)
        function names = demoNames()
            % Read the list from registeredDemos.m so that building the
            % parameters does not need examples/ on the path.
            root = fileparts(fileparts(mfilename('fullpath')));
            source = fileread(fullfile(root, 'examples', '+demoSupport', 'registeredDemos.m'));
            list = string(regexp(source, '"(demo\w+)"', 'match'));
            list = erase(list, '"');
            names = cell2struct(cellstr(list), cellstr(list), 2);
        end
    end
end
