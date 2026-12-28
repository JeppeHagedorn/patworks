function report = helpContract(root)
    %helpContract - Check every public function's help against the help contract
    %   REPORT = helpContract() reads each public .m file under +patworks
    %   (not +internal, not Contents.m) and returns a table with one row per
    %   file: Name, Namespace, File, the H1 summary, the Example code, and
    %   the problems found. It reads text only; nothing is executed.
    %
    %   The contract (docs/design/HELP_PLAN.md):
    %       H1        - "%name - summary", summary at most 80 characters
    %       Example   - an "Example:" block in the help
    %       SeeAlso   - a "See also" line
    %       Options   - every name-value option of the arguments block is
    %                   named in the help (for classes: anywhere in the
    %                   file's comments, so method help counts)
    %       Defaults  - an option whose default is a literal (a number or
    %                   numeric vector, true/false, or quoted text) and that
    %                   has its own entry line ("Name - ...", continuation
    %                   lines included) states that default: the entry
    %                   contains "default", the value itself, or defers to
    %                   another help ("as in", "as for", "see", "passed
    %                   to"). Empty defaults ([], "", struct(), ...) and
    %                   computed ones (obj.Confidence, PLS()) are not checked.
    %       References - public files in the method namespaces (see
    %                   citedNamespaces) have a "References:" section or a
    %                   dated citation (a year 1950-2029) in their help,
    %                   unless listed in uncitedFiles (elementary steps,
    %                   wrappers and helpers).
    %
    %   REPORT = helpContract(ROOT) checks the repository at ROOT.
    %
    %   Example:
    %       r = helpContract();
    %       groupsummary(r, "Namespace", @(ok) mean(ok), "Passes")
    %
    %   See also helpExamples
    arguments
        root (1,1) string = string(fileparts(fileparts(mfilename('fullpath'))))
    end
    files = dir(fullfile(root, '+patworks', '**', '*.m'));
    paths = string(fullfile({files.folder}, {files.name})).';
    paths = paths(~contains(paths, filesep + "+internal" + filesep) & ...
        ~endsWith(paths, "Contents.m"));
    n = numel(paths);
    [names, namespaces, summaries, examples, problems] = deal(strings(n, 1));
    for k = 1:n
        [names(k), namespaces(k), summaries(k), examples(k), problems(k)] = checkFile(root, paths(k));
    end
    report = table(names, namespaces, paths, summaries, examples, problems, problems == "", ...
        'VariableNames', {'Name', 'Namespace', 'File', 'Summary', 'Example', 'Problems', 'Passes'});
end

function [name, namespace, summary, example, problems] = checkFile(root, file)
    text = string(fileread(file));
    lines = splitlines(text);
    header = find(~cellfun(@isempty, regexp(cellstr(lines), '^\s*(function|classdef)\>', 'once')), 1);
    isClass = startsWith(strtrim(lines(header)), "classdef");
    help = strings(0, 1);
    for k = header + 1:numel(lines)
        if ~startsWith(strtrim(lines(k)), "%")
            break
        end
        help(end+1, 1) = regexprep(lines(k), '^\s*%', ''); %#ok<AGROW>
    end
    relative = extractAfter(file, strlength(root) + 1);
    parts = split(relative, filesep);
    packages = erase(parts(startsWith(parts, "+")), "+");
    name = strjoin([packages; erase(parts(end), ".m")], ".");
    namespace = "patworks";
    if numel(packages) > 1
        namespace = packages(2);
    end

    issues = strings(0, 1);
    summary = "";
    first = "";
    if ~isempty(help)
        first = strtrim(help(1));
    end
    h1 = regexp(char(first), '^\w+\s+-\s+(.+)$', 'tokens', 'once');
    if isempty(h1)
        issues(end+1) = "H1";
    else
        summary = string(h1{1});
        if strlength(summary) > 80
            issues(end+1) = "H1 longer than 80 characters";
        end
    end
    helpText = strjoin(help, newline);
    example = exampleBlock(help);
    if strlength(example) == 0
        issues(end+1) = "Example";
    end
    if ~contains(lower(helpText), "see also")
        issues(end+1) = "See also";
    end
    searchText = helpText;
    if isClass
        comments = lines(startsWith(strtrim(lines), "%"));
        searchText = strjoin(comments, newline);
    end
    tokens = regexp(char(text), '(?m)^\s*(?:options|opts)\.(\w+)', 'tokens');
    optionNames = unique(string(cellfun(@(t) t{1}, tokens, 'UniformOutput', false)));
    named = arrayfun(@(o) ~isempty(regexp(char(searchText), ['\<' char(o) '\>'], 'once')), optionNames);
    missing = optionNames(~named);
    if ~isempty(missing)
        issues(end+1) = "Options: " + strjoin(missing, ", ");
    end
    comments = regexprep(lines(startsWith(strtrim(lines), "%")), '^\s*%', '');
    undocumented = defaultsNotStated(lines, comments);
    if ~isempty(undocumented)
        issues(end+1) = "Defaults: " + strjoin(undocumented, ", ");
    end
    if ismember(namespace, citedNamespaces()) && ~ismember(name, uncitedFiles()) && ...
            ~hasCitation(help)
        issues(end+1) = "References";
    end
    problems = strjoin(issues, "; ");
end

function code = exampleBlock(help)
    % Lines after "Example:" or "Examples:" up to the next section heading
    % (a line indented like the help body that ends with ":") or "See also".
    code = "";
    start = find(~cellfun(@isempty, regexp(cellstr(help), '^\s*Examples?:\s*$', 'once')), 1);
    if isempty(start)
        return
    end
    body = strings(0, 1);
    for k = start + 1:numel(help)
        line = help(k);
        trimmed = strtrim(line);
        if startsWith(lower(trimmed), "see also") || ...
                (~isempty(regexp(line, '^\s{1,3}\S.*:\s*$', 'once')))
            break
        end
        body(end+1, 1) = line; %#ok<AGROW>
    end
    while ~isempty(body) && strtrim(body(end)) == ""
        body(end) = [];
    end
    if isempty(body)
        return
    end
    nonblank = cellstr(body(strtrim(body) ~= ""));
    indent = min(cellfun(@(s) numel(regexp(s, '^\s*', 'match', 'once')), nonblank));
    body = extractAfter(pad(body, indent), indent);
    code = strjoin(body, newline);
end

function names = citedNamespaces()
    % Namespaces whose public files implement published methods.
    names = ["preprocessing" "regression" "classification" "decomposition" ...
        "featureSelection" "outliers" "detection" "explain" "augmentation" ...
        "multiway" "adaptation" "doe"];
end

function names = uncitedFiles()
    % Files of the cited namespaces that need no References section:
    % elementary steps (centering, clipping, plain filters, range
    % selection), wrappers and apply/score helpers of a cited fit function,
    % and plumbing. RubberbandBaseline, SpectralRegistration,
    % PiecewiseSpectralRegistration and ConsistencyRegressor have no single
    % published source.
    names = [
        "patworks.preprocessing.BandNormalizer"
        "patworks.preprocessing.CenteredVectorNormalizer"
        "patworks.preprocessing.ConstantBaseline"
        "patworks.preprocessing.FittedImputer"
        "patworks.preprocessing.GaussianSmoother"
        "patworks.preprocessing.GroupCenter"
        "patworks.preprocessing.IndexSelector"
        "patworks.preprocessing.LinearBaseline"
        "patworks.preprocessing.MeanCenter"
        "patworks.preprocessing.MeanFilter"
        "patworks.preprocessing.MedianFilter"
        "patworks.preprocessing.MinMaxScaler"
        "patworks.preprocessing.NonNegativeClip"
        "patworks.preprocessing.PeakNormalizer"
        "patworks.preprocessing.RangeNormalizer"
        "patworks.preprocessing.RangeSelector"
        "patworks.preprocessing.ReferenceBaseline"
        "patworks.preprocessing.RubberbandBaseline"
        "patworks.preprocessing.SpectralBandFeatures"
        "patworks.preprocessing.SplineBaseline"
        "patworks.preprocessing.StandardScaler"
        "patworks.preprocessing.VectorNormalizer"
        "patworks.preprocessing.normalizationReport"
        "patworks.regression.BiasCorrectedRegressor"
        "patworks.regression.ConsistencyRegressor"
        "patworks.regression.PredictionEnsemble"
        "patworks.regression.correctBias"
        "patworks.detection.applyNetAnalyteSignal"
        "patworks.detection.applyTargetDetection"
        "patworks.detection.scoreTargetTiles"
        "patworks.explain.PredictionGateway"
        "patworks.explain.mathworksAvailable"
        "patworks.explain.mathworksExplain"
        "patworks.explain.plotImportance"
        "patworks.augmentation.AddNoise"
        "patworks.augmentation.BaselineShift"
        "patworks.augmentation.FractionalShift"
        "patworks.augmentation.GaussianBroadening"
        "patworks.augmentation.IndexShift"
        "patworks.augmentation.SpectrumScale"
        "patworks.augmentation.seedGlobalRandomState"
        "patworks.adaptation.MetadataFunctionTransformer"
        "patworks.adaptation.PiecewiseSpectralRegistration"
        "patworks.adaptation.SpectralRegistration"
        "patworks.adaptation.XAxisInterpolator"
        "patworks.adaptation.addOffset"
        "patworks.adaptation.checkMetadataFunction"
        "patworks.adaptation.divideByReference"
        "patworks.adaptation.scaleByFactor"
        "patworks.adaptation.subtractReference"
        "patworks.doe.FactorSchema"
        "patworks.doe.addRuns"
        "patworks.doe.diagnostics"
        "patworks.doe.exportPlan"
        "patworks.doe.joinResults"
        "patworks.doe.joinSpectra"
        "patworks.doe.linearConstraint"
        "patworks.doe.modelMatrix"
        "patworks.doe.optimizeCandidates"
        "patworks.doe.planRunSheet"
        ];
end

function cited = hasCitation(help)
    % A "References:" (or "Reference:") line, or a year 1950-2029.
    cited = any(~cellfun(@isempty, regexp(cellstr(help), '^\s*References?:', 'once'))) || ...
        ~isempty(regexp(char(strjoin(help, newline)), '\<(19[5-9]\d|20[0-2]\d)\>', 'once'));
end

function undocumented = defaultsNotStated(lines, comments)
    % Options with a literal default whose own entry line does not state it.
    [names, values] = argumentDefaults(lines);
    undocumented = strings(1, 0);
    for k = 1:numel(names)
        kind = literalKind(values(k));
        if kind == ""
            continue
        end
        entry = optionEntry(comments, names(k));
        if entry ~= "" && ~statesDefault(entry, values(k), kind)
            undocumented(end+1) = names(k); %#ok<AGROW>
        end
    end
end

function [names, values] = argumentDefaults(lines)
    % First default of each options./opts. field in the arguments blocks.
    names = strings(0, 1);
    values = strings(0, 1);
    inBlock = false;
    for k = 1:numel(lines)
        code = char(lines(k));
        percent = find(code == '%', 1);
        if ~isempty(percent)
            code = code(1:percent - 1);
        end
        code = strtrim(code);
        if ~inBlock
            inBlock = ~isempty(regexp(code, '^arguments\>', 'once'));
            continue
        end
        if strcmp(code, 'end')
            inBlock = false;
            continue
        end
        token = regexp(code, '^(?:options|opts)\.(\w+)\>(.*)$', 'tokens', 'once');
        if isempty(token) || any(names == string(token{1}))
            continue
        end
        rest = regexprep(token{2}, '\{.*\}', '');
        value = regexp(rest, '(?<![=<>~])=(?!=)\s*(.+)$', 'tokens', 'once');
        if ~isempty(value)
            names(end+1, 1) = string(token{1}); %#ok<AGROW>
            values(end+1, 1) = string(strtrim(value{1})); %#ok<AGROW>
        end
    end
end

function kind = literalKind(value)
    number = '-?(\d+\.?\d*|\.\d+)([eE][-+]?\d+)?';
    if ~isempty(regexp(char(value), ['^\[?\s*' number '(\s*[ ,]\s*' number ')*\s*\]?$'], 'once')) || ...
            any(value == ["Inf" "-Inf"])
        kind = "number";
    elseif any(value == ["true" "false"])
        kind = "logical";
    elseif ~isempty(regexp(char(value), '^(["''])(.+)\1$', 'once'))
        kind = "text";
    else
        kind = "";
    end
end

function entry = optionEntry(comments, name)
    % The option's entry: a comment line "Name - ..." (or "A, Name - ...")
    % and its more deeply indented continuation lines.
    entry = "";
    pattern = '^(\s*)(\w[\w ,/]*?)\s+-\s';
    for k = 1:numel(comments)
        token = regexp(char(comments(k)), pattern, 'tokens', 'once');
        if isempty(token)
            continue
        end
        listed = split(string(strtrim(token{2})), regexpPattern("[ ,/]+"));
        if ~any(listed == name)
            continue
        end
        indent = numel(token{1});
        entry = comments(k);
        for j = k + 1:numel(comments)
            next = char(comments(j));
            if isempty(strtrim(next))
                break
            end
            nextIndent = numel(regexp(next, '^\s*', 'match', 'once'));
            if nextIndent <= indent || ...
                    (nextIndent <= indent + 2 && ~isempty(regexp(next, pattern, 'once')))
                break
            end
            entry = entry + " " + string(next);
        end
        return
    end
end

function stated = statesDefault(entry, value, kind)
    text = char(entry);
    if ~isempty(regexpi(text, 'default|\<as (in|for)\>|\<see\>|passed to', 'once'))
        stated = true;
        return
    end
    switch kind
        case "number"
            stated = all(ismember(literalNumbers(value), literalNumbers(text)));
        case "logical"
            stated = ~isempty(regexp(text, ['\<' char(value) '\>'], 'once'));
        otherwise
            quoted = regexp(char(value), '^["''](.+)["'']$', 'tokens', 'once');
            stated = contains(text, quoted{1});
    end
end

function values = literalNumbers(text)
    tokens = regexp(char(text), ...
        '(?<![\w.])-?(\d+\.?\d*|\.\d+)([eE][-+]?\d+)?(?![\w.])|(?<!\w)-?Inf(?!\w)', 'match');
    values = str2double(string(tokens));
end
