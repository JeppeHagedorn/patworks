function [clean, kind] = isCleanError(identifier)
    %isCleanError - Classify an error identifier as clean or as an internal crash
    %   [CLEAN,KIND] = testSupport.isCleanError(ID) returns CLEAN = true when
    %   the error identifier ID is one PATworks wants users to see: a PATworks
    %   identifier (patworks:*) or an argument-validation identifier raised by
    %   an arguments block or a MATLAB validator (MATLAB:validators:*,
    %   MATLAB:validation:*, MATLAB:expected*, ...). KIND is
    %
    %       "validation" - argument validation (arguments blocks, validators,
    %                      validateattributes, inputParser, patworks:arguments:*)
    %       "patworks"   - any other patworks:* identifier
    %       "crash"      - MATLAB's internal errors reaching the public API
    %                      (out-of-range index, missing field, dimension
    %                      mismatch, ...) and errors without an identifier
    %       "other"      - any other MATLAB identifier (not clean)
    %
    %   The shared rule of ConformanceTest and OptionContractTest: a public
    %   entry may reject an input only with a clean error; a "crash" means an
    %   unchecked value reached internal code.
    %
    %   See also ConformanceTest, OptionContractTest
    arguments
        identifier (1,1) string
    end
    if ismissing(identifier) || strlength(identifier) == 0
        clean = false;
        kind = "crash";
        return
    end
    validationPrefixes = ["MATLAB:validators:", "MATLAB:validation:", "MATLAB:InputParser:", ...
        "MATLAB:type:", "patworks:arguments:"];
    validationIds = ["MATLAB:invalidType", "MATLAB:expectedScalar", "MATLAB:nologicalnan"];
    if any(startsWith(identifier, validationPrefixes)) || any(identifier == validationIds) || ...
            ~isempty(regexp(identifier, '^MATLAB:(\w+:)?(expected\w+|unrecognizedStringChoice)$', 'once'))
        clean = true;
        kind = "validation";
        return
    end
    crashIds = ["MATLAB:badsubscript", "MATLAB:nonExistentField", "MATLAB:noSuchMethodOrField", ...
        "MATLAB:UndefinedFunction", "MATLAB:undefinedVarOrFunction", "MATLAB:dimagree", ...
        "MATLAB:sizeDimensionsMustMatch", "MATLAB:subsassigndimmismatch", ...
        "MATLAB:subsassignnumelmismatch", "MATLAB:cellRefFromNonCell", ...
        "MATLAB:structRefFromNonStruct", "MATLAB:minrhs", "MATLAB:TooManyInputs", ...
        "MATLAB:maxrhs", "MATLAB:needMoreRhsOutputs", "MATLAB:unassignedOutputs", ...
        "MATLAB:emptyObjectDotAssignment", "MATLAB:heterogeneousStrucAssignment", ...
        "MATLAB:matrix:singleSubscriptNumelMismatch", "MATLAB:innerdim", "MATLAB:nomem", ...
        "MATLAB:array:SizeLimitExceeded", "MATLAB:colon:nonFiniteEndpoint", ...
        "MATLAB:getReshapeDims:notSameNumel", "MATLAB:horzcat:dimagree", "MATLAB:vertcat:dimagree"];
    crashPrefixes = ["MATLAB:index:", "MATLAB:catenate:", "MATLAB:mtimes", "MATLAB:sum:", ...
        "MATLAB:table:", "MATLAB:subscripting:"];
    if any(identifier == crashIds) || any(startsWith(identifier, crashPrefixes))
        clean = false;
        kind = "crash";
        return
    end
    if startsWith(identifier, "patworks:")
        clean = true;
        kind = "patworks";
        return
    end
    clean = false;
    kind = "other";
end
