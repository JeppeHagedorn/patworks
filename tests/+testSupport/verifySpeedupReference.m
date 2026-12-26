function verifySpeedupReference(testCase, name)
    %verifySpeedupReference - Check one speed-up block against version 1.2.0
    %   testSupport.verifySpeedupReference(TESTCASE, NAME) computes block
    %   NAME with the current code (testSupport.speedupResults) and verifies
    %   that it equals the stored results of version 1.2.0
    %   (testSupport.speedupReference). Logical, integer and string fields
    %   must be equal. Doubles may differ by 1e-10 of their own size or of
    %   the largest element of their field: the file was written on one
    %   operating system and is read on two.
    %
    %   Example:
    %       testSupport.verifySpeedupReference(testCase, "StepwiseCLS");
    %
    %   See also testSupport.speedupResults, testSupport.speedupReference
    expected = testSupport.speedupReference(name);
    actual = testSupport.speedupResults(name);
    compareValue(testCase, actual, expected, string(name));
end

function compareValue(testCase, actual, expected, label)
    if isstruct(expected)
        testCase.assertClass(actual, 'struct', label);
        testCase.assertEqual(sort(fieldnames(actual)), sort(fieldnames(expected)), label);
        fields = fieldnames(expected);
        for k = 1:numel(fields)
            compareValue(testCase, actual.(fields{k}), expected.(fields{k}), label + "." + fields{k});
        end
    elseif isa(expected, 'double')
        testCase.verifyEqual(actual, expected, label, ...
            'RelTol', 1e-10, 'AbsTol', 1e-10 * max([0; abs(expected(:))]));
    else
        testCase.verifyEqual(actual, expected, label);
    end
end
