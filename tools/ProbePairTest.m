classdef ProbePairTest < matlab.unittest.TestCase
    % Temporary probe: closes Response surface and opens Workbench, repeatedly.
    methods (Test)
        function pairs(testCase)
            report = ipadCheck(Windows=repmat(["ResponseSurface" "Workbench"], 1, 60), ...
                Visible="off", PauseBetweenSteps=false);
            testCase.verifyEqual(height(report), 120);
        end
    end
end
