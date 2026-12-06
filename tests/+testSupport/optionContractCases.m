function [cases, signatures] = optionContractCases()
    %optionContractCases - Generated invalid-option cases from functionSignatures.json
    %   CASES = testSupport.optionContractCases() returns a scalar struct for
    %   a matlab.unittest TestParameter. Each field (for example
    %   PLS_NumComponents_nonInteger) holds a struct with Entry (the public
    %   function or class, e.g. "patworks.regression.PLS"), Option, Kind,
    %   Value (an invalid value from testSupport.badOptionValues) and Key
    %   ("Entry/Option/Kind", the name used by tests/fixtures/minimal_calls.json).
    %
    %   [CASES,SIGNATURES] = testSupport.optionContractCases() also returns
    %   a struct array with Entry and Options (the namevalue option names)
    %   of every entry in functionSignatures.json.
    %
    %   See also OptionContractTest, testSupport.badOptionValues
    root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
    file = fullfile(root, 'functionSignatures.json');
    json = fileread(file);
    % jsondecode turns the dotted entry names into field names; recover the
    % names, in file order, from the top-level keys of the pretty-printed file.
    entryNames = regexp(json, '^  "([^"]+)"[ \t]*:', 'tokens', 'lineanchors');
    entryNames = string(cellfun(@(c) c{1}, entryNames, 'UniformOutput', false));
    decoded = jsondecode(json);
    decodedNames = fieldnames(decoded);
    if numel(decodedNames) ~= numel(entryNames)
        error('testSupport:SignatureKeys', ...
            'Could not match %d signature keys to %d decoded entries.', numel(entryNames), numel(decodedNames));
    end
    cases = struct();
    signatures = struct('Entry', {}, 'Options', {});
    for index = 1:numel(entryNames)
        entry = entryNames(index);
        if ~startsWith(entry, "patworks.")
            continue
        end
        definition = decoded.(decodedNames{index});
        inputs = {};
        if isfield(definition, 'inputs') && ~isempty(definition.inputs)
            inputs = definition.inputs;
            if isstruct(inputs)
                inputs = num2cell(inputs);
            end
        end
        options = strings(1, 0);
        for k = 1:numel(inputs)
            spec = inputs{k};
            if ~isfield(spec, 'kind') || ~strcmp(spec.kind, 'namevalue')
                continue
            end
            options(end + 1) = string(spec.name); %#ok<AGROW>
            declaredType = [];
            if isfield(spec, 'type')
                declaredType = spec.type;
            end
            bad = testSupport.badOptionValues(declaredType);
            for b = 1:numel(bad)
                value = struct('Entry', entry, 'Option', string(spec.name), ...
                    'Kind', bad(b).Kind, 'Value', {bad(b).Value}, ...
                    'Key', entry + "/" + string(spec.name) + "/" + bad(b).Kind);
                name = caseName(entry, spec.name, bad(b).Kind);
                name = matlab.lang.makeUniqueStrings(name, fieldnames(cases), namelengthmax);
                cases.(name) = value;
            end
        end
        signatures(end + 1) = struct('Entry', entry, 'Options', options); %#ok<AGROW>
    end
end

function name = caseName(entry, option, kind)
    % Short readable name: drop "patworks." and the namespace of
    % namespaced functions, keep class and method names.
    parts = split(entry, ".");
    if numel(parts) >= 3
        parts = parts(3:end);
    else
        parts = parts(2:end);
    end
    name = strjoin([reshape(parts, 1, []), string(option), string(kind)], "_");
    name = matlab.lang.makeValidName(char(name));
    if numel(name) > namelengthmax
        name = name(1:namelengthmax);
    end
end
