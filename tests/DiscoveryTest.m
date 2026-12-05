classdef DiscoveryTest < matlab.unittest.TestCase
    %DiscoveryTest - Verify deterministic native callable discovery
    methods (Test)
        function selectorFilterMatchesSourceMixins(testCase)
            entries = patworks.utils.allEstimators('selector');

            testCase.verifyEqual(string(entries(:,1)), ...
                ["IndexSelector";"RangeSelector";"SRSelector";"VIPSelector"]);
            testCase.verifyTrue(all(cellfun(@(value) isa(value,'function_handle'),entries(:,2))));
        end

        function unionFilterDeduplicatesAndPreservesClassificationMixins(testCase)
            entries = patworks.utils.allEstimators(["classifier" "regressor"]);

            testCase.verifyEqual(string(entries(:,1)),["PLS";"PLSDA"]);
        end

        function emptyClusterFilterReturnsTwoColumnCellArray(testCase)
            entries = patworks.utils.allEstimators('cluster');

            testCase.verifySize(entries,[0 2]);
        end

        function rejectsUnknownOrNontextFilters(testCase)
            testCase.verifyError(@() patworks.utils.allEstimators('density'), ...
                'patworks:utils:InvalidTypeFilter');
            testCase.verifyError(@() patworks.utils.allEstimators(1), ...
                'patworks:utils:InvalidTypeFilter');
        end

        function exposesConcreteDisplayConstructors(testCase)
            entries = patworks.utils.allDisplays();

            testCase.verifySize(entries,[10 2]);
            testCase.verifyFalse(any(string(entries(:,1))=="Display"));
            testCase.verifyTrue(all(endsWith(string(entries(:,1)),"Plot")));
        end

        function exposesActualAdaptationFunctionNames(testCase)
            entries = patworks.utils.allFunctions();

            testCase.verifyTrue(any(string(entries(:,1))=="subtractReference"));
            testCase.verifyTrue(any(string(entries(:,1))=="checkMetadataFunction"));
            testCase.verifyFalse(any(string(entries(:,1))=="allFunctions"));
            testCase.verifyFalse(any(string(entries(:,1))=="loadCoffee"));
        end
    end
end
