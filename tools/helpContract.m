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
