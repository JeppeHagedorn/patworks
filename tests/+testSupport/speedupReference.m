function values = speedupReference(name, options)
    %speedupReference - Stored results of version 1.2.0 for one speed-up block
    %   VALUES = testSupport.speedupReference(NAME) returns block NAME of
    %   tests/fixtures/speedup_reference.json with the fields that
    %   testSupport.speedupResults(NAME) returns. NAME is "RobustPLS",
    %   "VSN", "StepwiseCLS" or "DesignSpace"; "Provenance" returns where
    %   the file came from (Commit, MATLAB, Architecture, DateUTC).
    %
    %   It raises an error, so that a test fails and is not skipped:
    %       patworks:test:MissingSpeedupReference - the file is not there
    %       patworks:test:WrongSpeedupBaseline    - its values do not come
    %                           from the 1.2.0 commit
    %       patworks:test:MissingSpeedupBlock     - it has no block NAME
    %       patworks:test:ChangedSpeedupInputs    - testSupport.speedupCases
    %                           no longer builds the inputs of block NAME
    %
    %   testSupport.speedupReference(NAME, File=F) reads another file.
    %
    %   See also testSupport.speedupCases, testSupport.verifySpeedupReference
    arguments
        name (1,1) string {mustBeMember(name, ...
            ["RobustPLS" "VSN" "StepwiseCLS" "DesignSpace" "Provenance"])}
        options.File (1,1) string = ""
    end
    if options.File == ""
        options.File = fullfile(fileparts(fileparts(mfilename('fullpath'))), ...
            'fixtures', 'speedup_reference.json');
    end
    cases = testSupport.speedupCases();
    if ~isfile(options.File)
        error('patworks:test:MissingSpeedupReference', ...
            ['%s does not exist. It stores results that the code of version 1.2.0 (commit %s) ' ...
            'computed for testSupport.speedupCases, and the comparisons with 1.2.0 need it. ' ...
            'The "fixture" job of .github/workflows/speedup-benchmark.yml writes it: push the ' ...
            'commit to a branch whose name starts with claude/speedup-fixture, take ' ...
            'speedup_reference.json from the artifact or the job log and commit it. Newer code ' ...
            'must not write it (see tools/makeSpeedupFixture.m).'], options.File, cases.BaselineCommit);
    end
    stored = jsondecode(fileread(options.File));
    if ~isfield(stored, 'Provenance') || ~isfield(stored.Provenance, 'Commit') || ...
            string(stored.Provenance.Commit) ~= cases.BaselineCommit
        error('patworks:test:WrongSpeedupBaseline', ...
            '%s does not hold values of version 1.2.0 (commit %s).', options.File, cases.BaselineCommit);
    end
    if name == "Provenance"
        values = decodeValue(stored.Provenance);
        return
    end
    if ~isfield(stored, name) || ~all(isfield(stored.(name), {'InputCheck', 'Values'}))
        error('patworks:test:MissingSpeedupBlock', '%s has no complete block %s.', options.File, name);
    end
    expected = decodeValue(stored.(name).InputCheck);
    actual = cases.(name).InputCheck;
    if ~isequal(size(expected), size(actual)) || any(abs(actual - expected) > 1e-12 * abs(expected))
        error('patworks:test:ChangedSpeedupInputs', ...
            ['The inputs of block %s in testSupport.speedupCases are not those of %s. Restore them, ' ...
            'or have the "fixture" job of the speed-up workflow write the file again.'], ...
            name, options.File);
    end
    values = decodeValue(stored.(name).Values);
end

function value = decodeValue(value)
    % Undo testSupport.encodeSpeedupReference on the output of jsondecode.
    if ischar(value)
        value = string(value);
        return
    end
    fields = fieldnames(value);
    if isequal(sort(fields), {'Class'; 'Size'; 'Values'})
        numbers = reshape(double(value.Values), reshape(double(value.Size), 1, []));
        if strcmp(value.Class, 'logical')
            value = numbers ~= 0;
        else
            value = cast(numbers, value.Class);
        end
        return
    end
    for k = 1:numel(fields)
        value.(fields{k}) = decodeValue(value.(fields{k}));
    end
end
