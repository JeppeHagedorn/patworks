function [recipes, discovered, skipped, problems] = conformanceRecipes()
    %conformanceRecipes - Discover estimator classes and resolve their conformance recipes
    %   [RECIPES,DISCOVERED,SKIPPED,PROBLEMS] = testSupport.conformanceRecipes()
    %   scans +patworks/**.m (outside +internal folders) for concrete value
    %   classes with a public fit method: every estimator, transformer,
    %   selector, detector and Pipeline. Each is matched with its entry in
    %   tests/fixtures/conformance_recipes.json; a class without an entry
    %   gets the default recipe of its namespace (classification: fit on
    %   X and class labels; regression and featureSelection: X and a numeric
    %   response; multiway: a 3-way array; anything else: X alone).
    %
    %   RECIPES    - containers.Map, class name -> resolved recipe struct,
    %                runnable classes only
    %   DISCOVERED - string array of every discovered class
    %   SKIPPED    - containers.Map, class name -> reason (from the JSON)
    %   PROBLEMS   - string array of recipe errors: entries naming classes
    %                that are not discovered, skips without a reason,
    %                unknown fit kinds, classes without an apply method
    %
    %   Resolved recipe fields: Class, Construct (expression in X and y),
    %   Kind ("X", "X,y", "X,labels", "tensor", "tensor,y", "paired"), Fit
    %   (expression in obj, X, y and M, where M is X as a numeric array),
    %   Apply (expression in fitted, X, y and M), Method ("predict",
    %   "transform" or "score"), Slow, FeatureMismatchId, MissingX,
    %   MissingY, Requires, ManyComponents, OutputColumns, KnownBugs and
    %   Exclude (containers.Map from "<check>" or "<check>:<case>" to a
    %   reason; checks are the names listed in ConformanceTest).
    %
    %   See also ConformanceTest, testSupport.conformanceData
    root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
    discovered = discoverClasses(root);
    data = jsondecode(fileread(fullfile(root, 'tests', 'fixtures', 'conformance_recipes.json')));
    problems = strings(0, 1);

    entries = asCell(data.recipes);
    byName = containers.Map('KeyType', 'char', 'ValueType', 'any');
    for k = 1:numel(entries)
        name = string(entries{k}.class);
        if isKey(byName, char(name))
            problems(end + 1, 1) = name + ": listed twice in recipes."; %#ok<AGROW>
        end
        byName(char(name)) = entries{k};
    end
    skipped = containers.Map('KeyType', 'char', 'ValueType', 'any');
    skipList = asCell(data.skipped);
    for k = 1:numel(skipList)
        name = string(skipList{k}.class);
        reason = "";
        if isfield(skipList{k}, 'reason')
            reason = strtrim(string(skipList{k}.reason));
        end
        if strlength(reason) == 0
            problems(end + 1, 1) = name + ": skipped without a reason."; %#ok<AGROW>
        end
        if isKey(byName, char(name))
            problems(end + 1, 1) = name + ": both skipped and given a recipe."; %#ok<AGROW>
        end
        skipped(char(name)) = reason;
    end
    named = [string(keys(byName)), string(keys(skipped))];
    stale = setdiff(named, discovered);
    for k = 1:numel(stale)
        problems(end + 1, 1) = stale(k) + ": named in conformance_recipes.json but not " + ...
            "discovered as a concrete class with a public fit method."; %#ok<AGROW>
    end

    recipes = containers.Map('KeyType', 'char', 'ValueType', 'any');
    for k = 1:numel(discovered)
        name = discovered(k);
        if isKey(skipped, char(name))
            continue
        end
        entry = struct();
        if isKey(byName, char(name))
            entry = byName(char(name));
        end
        [recipe, problem] = resolveRecipe(name, entry);
        if strlength(problem) > 0
            problems(end + 1, 1) = name + ": " + problem; %#ok<AGROW>
            continue
        end
        recipes(char(name)) = recipe;
    end
end

function names = discoverClasses(root)
    % Concrete value classes under +patworks with a public fit method.
    listing = dir(fullfile(root, '+patworks', '**', '*.m'));
    names = strings(0, 1);
    for k = 1:numel(listing)
        folder = string(listing(k).folder);
        parts = split(extractAfter(replace(folder, "\", "/"), strlength(root)), "/");
        parts = parts(strlength(parts) > 0);
        if any(parts == "+internal") || ~all(startsWith(parts, "+"))
            continue
        end
        source = fileread(fullfile(listing(k).folder, listing(k).name));
        if isempty(regexp(source, '^\s*classdef\s', 'once', 'lineanchors'))
            continue
        end
        [~, base] = fileparts(listing(k).name);
        name = strjoin([extractAfter(parts(:).', 1), string(base)], ".");
        mc = meta.class.fromName(char(name));
        if isempty(mc) || mc.Abstract || any(strcmp(superclasses(char(name)), 'handle'))
            continue
        end
        if any(publicMethods(mc) == "fit")
            names(end + 1, 1) = name; %#ok<AGROW>
        end
    end
    names = sort(names);
end

function names = publicMethods(mc)
    list = mc.MethodList;
    public = arrayfun(@(m) ischar(m.Access) && strcmp(m.Access, 'public') && ~m.Abstract, list);
    names = string({list(public).Name});
end

function [recipe, problem] = resolveRecipe(name, entry)
    problem = "";
    parts = split(name, ".");
    namespace = "";
    if numel(parts) >= 3
        namespace = parts(2);
    end
    switch namespace
        case "classification"
            kind = "X,labels";
        case {"regression", "featureSelection"}
            kind = "X,y";
        case "multiway"
            kind = "tensor";
        otherwise
            kind = "X";
    end
    kind = textField(entry, 'fit', kind);
    fits = struct('X', "fit(obj, X)", 'X_y', "fit(obj, X, y)", 'X_labels', "fit(obj, X, y)", ...
        'tensor', "fit(obj, X)", 'tensor_y', "fit(obj, X, y)", ...
        'paired', "fit(obj, X, Metadata=struct('XSource', 1.05 * M + 0.02))");
    key = char(replace(kind, ",", "_"));
    if ~isfield(fits, key)
        recipe = struct();
        problem = "unknown fit kind """ + kind + """.";
        return
    end
    methodsOf = publicMethods(meta.class.fromName(char(name)));
    candidates = ["predict", "transform", "score"];
    available = candidates(ismember(candidates, methodsOf));
    method = textField(entry, 'method', "");
    if strlength(method) == 0 && ~isempty(available)
        method = available(1);
    end
    apply = textField(entry, 'apply', "");
    if strlength(apply) == 0
        if strlength(method) == 0
            recipe = struct();
            problem = "no predict, transform or score method; give ""apply"" or skip the class.";
            return
        end
        apply = method + "(fitted, X)";
    end
    checks = ["valueSemantics", "independence", "spectralData", "wrongWidth", "nonFiniteX", "missingY", ...
        "edgeShapes", "saveLoad", "determinism", "sideEffects", "outputSizes"];
    [knownBugs, problem] = reasonMap(entry, 'knownBugs', checks);
    if strlength(problem) > 0
        recipe = struct();
        return
    end
    [exclude, problem] = reasonMap(entry, 'exclude', checks);
    if strlength(problem) > 0
        recipe = struct();
        return
    end
    mismatch = "patworks:estimator:FeatureMismatch";
    if isfield(entry, 'featureMismatchId')
        mismatch = reshape(string(entry.featureMismatchId), 1, []);
    end
    recipe = struct('Class', name, ...
        'Construct', textField(entry, 'construct', name + "()"), ...
        'Kind', kind, ...
        'Fit', textField(entry, 'fitExpression', fits.(key)), ...
        'Apply', apply, ...
        'Method', method, ...
        'Slow', logicalField(entry, 'slow'), ...
        'FeatureMismatchId', mismatch, ...
        'MissingX', logicalField(entry, 'missingX'), ...
        'MissingY', logicalField(entry, 'missingY'), ...
        'Requires', textField(entry, 'requires', ""), ...
        'ManyComponents', textField(entry, 'manyComponents', ""), ...
        'OutputColumns', numericField(entry, 'outputColumns'), ...
        'KnownBugs', knownBugs, ...
        'Exclude', exclude);
end

function [reasons, problem] = reasonMap(entry, name, checks)
    % containers.Map "<check>" or "<check>:<case>" -> reason.
    reasons = containers.Map('KeyType', 'char', 'ValueType', 'any');
    problem = "";
    if ~isfield(entry, name)
        return
    end
    items = asCell(entry.(name));
    for k = 1:numel(items)
        check = string(items{k}.check);
        reason = "";
        if isfield(items{k}, 'reason')
            reason = strtrim(string(items{k}.reason));
        end
        if ~any(extractBefore(check + ":", ":") == checks)
            problem = name + " names an unknown check """ + check + """.";
            return
        end
        if strlength(reason) == 0
            problem = name + " entry """ + check + """ has no reason.";
            return
        end
        reasons(char(check)) = reason;
    end
end

function value = textField(entry, name, default)
    value = default;
    if isfield(entry, name) && ~isempty(entry.(name))
        value = string(entry.(name));
    end
end

function value = logicalField(entry, name)
    value = isfield(entry, name) && isequal(entry.(name), true);
end

function value = numericField(entry, name)
    value = [];
    if isfield(entry, name)
        value = double(entry.(name));
    end
end

function items = asCell(value)
    if isempty(value)
        items = {};
    elseif isstruct(value)
        items = num2cell(value);
    else
        items = value;
    end
end
