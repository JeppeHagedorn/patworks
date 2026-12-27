classdef SkillExamplesTest < matlab.unittest.TestCase
    %SkillExamplesTest - The usage skill stays runnable, exact, stand-alone and small
    %   The skill in skills/patworks-matlab is written for a small language
    %   model that reads only those files, so every statement in them must
    %   be true of this toolbox:
    %     - every ```matlab block of SKILL.md and each module runs (blocks
    %       of one file share a workspace, as in GuideExamplesTest; a block
    %       after "<!-- not run ... -->" is skipped);
    %     - every patworks.* name written in the files exists, and every
    %       Name= option written in a call is an option of that function;
    %     - links stay inside the skill folder, the router lists every
    %       module, and no file points to docs/ or the source;
    %     - the router and each module stay within a size budget, so that a
    %       task loads about ten thousand characters, not the whole skill
    %       (tools/runSkillTrial.py records what a small model really reads);
    %       the sum over all files has no limit, because a task reads only
    %       the router and one or two modules.
    %   The same holds for the companion skills (every other skills/*/SKILL.md,
    %   each a stand-alone file within CompanionBudget) and for the runnable
    %   contributor references listed in contributorFiles; their examples
    %   run and their names and options exist.
    %
    %   See also testSupport.markdownBlocks, GuideExamplesTest

    properties (Constant)
        RouterBudget = 6500    % characters of SKILL.md (rules, template, routing table)
        ModuleBudget = 5000    % characters of one module
        CompanionBudget = 5000 % characters of one companion skill
    end

    properties (TestParameter)
        File = SkillExamplesTest.runnableFiles()
        Companion = SkillExamplesTest.companionParameter()
    end

    properties
        Root
        Skill
    end

    methods (TestClassSetup)
        function setupPath(testCase)
            testCase.Root = string(fileparts(fileparts(mfilename('fullpath'))));
            testCase.Skill = fullfile(testCase.Root, "skills", "patworks-matlab");
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(testCase.Root));
        end
    end

    methods (Test, TestTags = {'Graphics', 'SkillExamples'})
        function examplesRun(testCase, File)
            runExamples(testCase, fullfile(testCase.Skill, File), File);
        end

        function companionExamplesRun(testCase, Companion)
            runExamples(testCase, fullfile(testCase.Root, Companion), Companion);
        end
    end

    methods
        function runExamples(testCase, file, label)
            oldPath = path;
            oldVis = get(groot, 'DefaultFigureVisible');
            oldFigs = findall(groot, 'Type', 'figure');
            oldStream = RandStream.getGlobalStream();
            oldState = oldStream.State;
            set(groot, 'DefaultFigureVisible', 'off');
            testCase.addTeardown(@() restoreSession(oldPath, oldVis, oldFigs, oldStream, oldState));
            % Examples write figures and reports to the current folder.
            testCase.applyFixture(matlab.unittest.fixtures.WorkingFolderFixture);

            [code, numbers, skipped] = testSupport.markdownBlocks(file);
            testCase.verifyNotEmpty(code, label + " has no runnable ```matlab example");
            code = assertTrueLines(code);
            [failures, seconds] = testSupport.runMarkdownBlocks(code, numbers);
            fprintf("%s: ran %d blocks in %.0f s, skipped %d, %d failed\n", ...
                label, numel(code), sum(seconds), skipped, numel(failures));
            testCase.verifyEmpty(failures, label + ":" + newline + strjoin(failures, newline));
        end
    end

    methods (Test)
        function everyNameAndOptionExists(testCase)
            files = SkillExamplesTest.skillFiles();
            problems = strings(0, 1);
            for k = 1:numel(files)
                text = string(fileread(fullfile(testCase.Skill, files(k))));
                problems = [problems; checkNames(testCase.Root, files(k), text)]; %#ok<AGROW>
                problems = [problems; checkTableNames(testCase.Root, files(k), text)]; %#ok<AGROW>
            end
            testCase.verifyEmpty(problems, "Names or options that do not exist:" + newline + ...
                strjoin(problems, newline));
        end

        function companionNamesAndOptionsExist(testCase)
            files = [SkillExamplesTest.companionFiles(); SkillExamplesTest.contributorFiles()];
            testCase.verifyNotEmpty(files);
            problems = strings(0, 1);
            for k = 1:numel(files)
                text = string(fileread(fullfile(testCase.Root, files(k))));
                problems = [problems; checkNames(testCase.Root, files(k), text)]; %#ok<AGROW>
            end
            testCase.verifyEmpty(problems, "Names or options that do not exist:" + newline + ...
                strjoin(problems, newline));
        end

        function companionSkillsStandAlone(testCase)
            % Each companion skill is one SKILL.md whose front matter names
            % its folder, links nowhere, and fits its budget (it ships whole:
            % PackagingManifestTest).
            files = SkillExamplesTest.companionFiles();
            testCase.verifyGreaterThanOrEqual(numel(files), 3);
            for k = 1:numel(files)
                text = regexprep(string(fileread(fullfile(testCase.Root, files(k)))), '\r\n', '\n');
                folder = extractBetween(files(k), "skills/", "/SKILL.md");
                front = regexp(text, '^---\n(.*?)\n---\n', 'tokens', 'once');
                testCase.verifyNotEmpty(front, files(k) + " has no front matter");
                if ~isempty(front)
                    testCase.verifyTrue(contains(front{1}, "name: " + folder + newline), ...
                        files(k) + ": the front matter name must be the folder name");
                    testCase.verifyTrue(contains(front{1}, "description: "), ...
                        files(k) + " has no description");
                end
                testCase.verifyFalse(contains(text, "]("), ...
                    files(k) + " links to another file; a companion skill stands alone");
                testCase.verifyFalse(contains(text, "docs/") || contains(text, "+patworks"), ...
                    files(k) + " points outside the skill (docs/ or +patworks)");
                testCase.verifyLessThanOrEqual(strlength(text), testCase.CompanionBudget, ...
                    sprintf("%s has %d characters; its budget is %d.", files(k), ...
                    strlength(text), testCase.CompanionBudget));
                others = dir(fullfile(testCase.Root, "skills", folder, "**", "*"));
                testCase.verifyEqual(nnz(~[others.isdir]), 1, ...
                    files(k) + ": a companion skill is the SKILL.md alone");
            end
        end

        function linksStayInsideTheSkill(testCase)
            files = SkillExamplesTest.skillFiles();
            problems = strings(0, 1);
            for k = 1:numel(files)
                text = fileread(fullfile(testCase.Skill, files(k)));
                targets = regexp(text, '\]\(([^)\s#]+)', 'tokens');
                for j = 1:numel(targets)
                    target = string(targets{j}{1});
                    if startsWith(target, "http")
                        continue
                    end
                    resolved = fullfile(fileparts(fullfile(testCase.Skill, files(k))), target);
                    if contains(target, "..") || ~isfile(resolved)
                        problems(end + 1, 1) = files(k) + " -> " + target; %#ok<AGROW>
                    end
                end
                if contains(text, "docs/") || contains(text, "+patworks")
                    problems(end + 1, 1) = files(k) + " points outside the skill (docs/ or +patworks)"; %#ok<AGROW>
                end
            end
            testCase.verifyEmpty(problems, strjoin(problems, newline));
        end

        function routerListsEveryModule(testCase)
            router = fileread(fullfile(testCase.Skill, "SKILL.md"));
            modules = dir(fullfile(testCase.Skill, "references", "*.md"));
            testCase.verifyNotEmpty(modules);
            for k = 1:numel(modules)
                testCase.verifyTrue(contains(router, "(references/" + modules(k).name + ")"), ...
                    "SKILL.md does not route to references/" + modules(k).name);
            end
        end

        function trialTasksFindTheirModule(testCase)
            % Each small-model trial task (tests/fixtures/skillTrials/
            % tasks.json, its tasks and its routingOnly requests) lists the
            % modules it needs, the main one first. The router routes every
            % one of them, and the main module's row shares a word with the
            % request and is among the three rows sharing the most words
            % with it: a deterministic stand-in for a small model's choice
            % (tools/test_skillContext.py applies the same rule). A request
            % that could be mistaken for another module's names that module
            % in notModules: its row must share fewer words.
            router = fileread(fullfile(testCase.Skill, "SKILL.md"));
            rows = regexp(router, '^\|\s*([^|\n]+?)\s*\|\s*\[[\w-]+\]\(references/([\w-]+)\.md\)', ...
                'tokens', 'lineanchors');
            testCase.assertNotEmpty(rows);
            names = string(cellfun(@(r) r{2}, rows, UniformOutput=false));
            words = cellfun(@(r) routeWords(r{1}), rows, UniformOutput=false);
            plan = jsondecode(fileread(fullfile(testCase.Root, "tests", "fixtures", ...
                "skillTrials", "tasks.json")));
            tasks = plan.tasks;
            if isstruct(tasks)
                tasks = num2cell(tasks);
            end
            extra = plan.routingOnly;
            if isstruct(extra)
                extra = num2cell(extra);
            end
            tasks = [reshape(tasks, 1, []), reshape(extra, 1, [])];
            testCase.verifyTrue(any(cellfun(@(t) string(t.modules{1}) == "missing-data", tasks)), ...
                "No trial request has missing-data as its main module");
            for k = 1:numel(tasks)
                task = tasks{k};
                testCase.assertTrue(isfield(task, 'modules'), task.id + " lists no modules");
                modules = string(task.modules);
                testCase.verifyTrue(all(ismember(modules, names)), ...
                    task.id + ": the router does not route " + strjoin(setdiff(modules, names), ", "));
                request = routeWords(task.prompt);
                scores = cellfun(@(w) numel(intersect(w, request)), words);
                testCase.verifyGreaterThan(sum(scores(names == modules(1))), 0, ...
                    task.id + ": the router row of " + modules(1) + " shares no word with the request");
                ranks = arrayfun(@(value) 1 + nnz(scores > value), scores);
                testCase.verifyLessThanOrEqual(ranks(names == modules(1)), 3, ...
                    task.id + ": its main module " + modules(1) + ...
                    " is not among the three best-matching router rows");
                if isfield(task, 'notModules')
                    others = string(task.notModules);
                    testCase.assertTrue(all(ismember(others, names)), ...
                        task.id + ": notModules names a module that the router does not route");
                    testCase.verifyLessThan(max(scores(ismember(names, others))), ...
                        scores(names == modules(1)), ...
                        task.id + ": the router row of " + strjoin(others, ", ") + ...
                        " matches as well as that of " + modules(1));
                end
            end
        end

        function appModulesCheckTheirResultsAgainstTheCode(testCase)
            % The app modules run headless, and their "isequal(...)   % true"
            % lines (the result of a window against its generated code)
            % are asserted when examplesRun runs them.
            for module = ["references/apps.md", "references/apps-modelling.md", "references/experiments.md"]
                [code, numbers] = testSupport.markdownBlocks(fullfile(testCase.Skill, module));
                testCase.verifyNotEmpty(code, module + " has no runnable example");
                checked = assertTrueLines(code);
                testCase.verifyTrue(any(contains(checked, "assert(isequal(")), ...
                    module + " checks no result against its generated code");
                testCase.verifyEqual(numel(numbers), numel(code));
            end
            testCase.verifyEqual(assertTrueLines("x = 1;" + newline + "isequal(x, 1)   % true"), ...
                "x = 1;" + newline + "assert(isequal(x, 1))");
        end

        function everyModuleHasARunnableExample(testCase)
            modules = dir(fullfile(testCase.Skill, "references", "*.md"));
            for k = 1:numel(modules)
                code = testSupport.markdownBlocks(fullfile(modules(k).folder, modules(k).name));
                testCase.verifyNotEmpty(code, modules(k).name + " has no runnable ```matlab example");
            end
        end

        function filesStayWithinTheSizeBudget(testCase)
            % A small model should load the router and one or two
            % modules for a task. Grow a budget only with trial evidence
            % that the extra text is needed (tests/fixtures/skillTrials).
            % The sum over all files is not limited: it does not measure
            % what a task costs, so a new subject may get its own module.
            files = SkillExamplesTest.skillFiles();
            for k = 1:numel(files)
                % Characters with Unix line ends, so a Windows checkout counts the same.
                count = strlength(regexprep(string(fileread(fullfile(testCase.Skill, files(k)))), '\r\n', '\n'));
                budget = testCase.ModuleBudget;
                if files(k) == "SKILL.md"
                    budget = testCase.RouterBudget;
                end
                testCase.verifyLessThanOrEqual(count, budget, ...
                    sprintf("%s has %d characters; its budget is %d. Move rare material to another module.", ...
                    files(k), count, budget));
            end
            % A task reads the router and one module, sometimes two.
            testCase.verifyLessThanOrEqual(testCase.RouterBudget + 2 * testCase.ModuleBudget, 16500);
        end
    end

    methods (Static)
        function files = skillFiles()
            % SKILL.md and the modules, relative to the skill folder.
            skill = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'skills', 'patworks-matlab');
            modules = dir(fullfile(skill, 'references', '*.md'));
            files = ["SKILL.md"; "references/" + string({modules.name}).'];
        end

        function files = companionFiles()
            % Every skills/<name>/SKILL.md except patworks-matlab, relative to the root.
            root = fileparts(fileparts(mfilename('fullpath')));
            found = dir(fullfile(root, 'skills', '*', 'SKILL.md'));
            names = regexprep(string({found.folder}).', '^.*[\\/]', '');
            names = sort(names(names ~= "patworks-matlab"));
            files = "skills/" + names + "/SKILL.md";
            files = reshape(files, [], 1);
        end

        function files = contributorFiles()
            % Contributor skill references whose examples run (not shipped).
            files = ".claude/skills/patworks-dev/references/numerical-tests.md";
        end

        function parameter = companionParameter()
            files = [SkillExamplesTest.companionFiles(); SkillExamplesTest.contributorFiles()];
            stems = regexprep(files, '^.*/skills/|/SKILL\.md$|\.md$', '');
            stems = regexprep(stems, '^\.claude/skills/|^skills/', '');
            parameter = cell2struct(cellstr(files), cellstr(matlab.lang.makeValidName(stems)), 1);
        end

        function parameter = runnableFiles()
            skill = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'skills', 'patworks-matlab');
            files = SkillExamplesTest.skillFiles();
            runnable = arrayfun(@(f) ~isempty(testSupport.markdownBlocks(fullfile(skill, f))), files);
            files = files(runnable);
            stems = regexprep(files, '^.*/|\.md$', '');
            parameter = cell2struct(cellstr(files), cellstr(matlab.lang.makeValidName(stems)), 1);
        end
    end
end

function problems = checkNames(root, file, text)
    % Every patworks.a.b name exists; options written in its call exist.
    problems = strings(0, 1);
    [names, ends] = regexp(text, 'patworks(?:\.[A-Za-z]\w*)+', 'match', 'end');
    characters = char(text);
    for k = 1:numel(names)
        rest = characters(ends(k) + 1:end);
        if startsWith(rest, ".<")
            continue   % a placeholder such as patworks.plot.<name>
        end
        source = resolveName(root, names(k));
        if source == ""
            problems(end + 1, 1) = file + ": " + names(k); %#ok<AGROW>
        elseif startsWith(rest, "(") && isfile(source)
            problems = [problems; checkOptions(file, names(k), source, rest)]; %#ok<AGROW>
        end
    end
end

function problems = checkTableNames(root, file, text)
    % In a file that declares "<!-- table names: patworks.x -->", a table
    % cell may write `Name(...)` for patworks.x.Name.
    problems = strings(0, 1);
    namespace = regexp(text, '<!--\s*table names:\s*([\w.]+)\s*-->', 'tokens', 'once');
    if isempty(namespace)
        return
    end
    lines = splitlines(text);
    lines = lines(startsWith(strtrim(lines), "|"));
    for k = 1:numel(lines)
        spans = regexp(lines(k), '`([^`]+)`', 'tokens');
        for j = 1:numel(spans)
            span = string(spans{j}{1});
            name = regexp(span, '^([A-Za-z]\w*)\(', 'tokens', 'once');
            if isempty(name)
                continue
            end
            full = string(namespace{1}) + "." + string(name{1});
            source = resolveName(root, full);
            if source == ""
                problems(end + 1, 1) = file + ": " + full + " (table)"; %#ok<AGROW>
            elseif isfile(source)
                rest = extractAfter(span, strlength(string(name{1})));
                problems = [problems; checkOptions(file, full, source, char(rest))]; %#ok<AGROW>
            end
        end
    end
end

function problems = checkOptions(file, name, source, rest)
    % REST starts at the opening parenthesis of the call.
    problems = strings(0, 1);
    depth = 0;
    top = blanks(0);
    for k = 1:numel(rest)
        c = rest(k);
        if any(c == '({[')
            depth = depth + 1;
            if depth > 1, c = ' '; end
        elseif any(c == ')}]')
            depth = depth - 1;
            if depth == 0, break, end
            c = ' ';
        elseif depth > 1
            c = ' ';
        end
        top(end + 1) = c; %#ok<AGROW>
    end
    options = regexp(top, '(?<![\w.])([A-Z]\w*)\s*=(?!=)', 'tokens');
    code = fileread(source);
    for k = 1:numel(options)
        option = options{k}{1};
        if isempty(regexp(code, ['\<' option '\>'], 'once'))
            problems(end + 1, 1) = file + ": " + name + "(" + option + "=...)"; %#ok<AGROW>
        end
    end
end

function source = resolveName(root, name)
    % The file or package folder behind patworks.a.b.c, or "" if none. A
    % trailing part may be a method or property named in the class file.
    parts = split(string(name), ".");
    parts(1) = [];
    source = fullfile(root, "+patworks");
    for k = 1:numel(parts)
        folder = fullfile(source, "+" + parts(k));
        file = fullfile(source, parts(k) + ".m");
        if isfolder(folder)
            source = folder;
        elseif isfile(file)
            code = fileread(file);
            for j = k + 1:numel(parts)
                if isempty(regexp(code, "\<" + parts(j) + "\>", 'once'))
                    file = "";
                    break
                end
            end
            source = file;
            return
        else
            source = "";
            return
        end
    end
end

function restoreSession(oldPath, oldVis, oldFigs, oldStream, oldState)
    created = setdiff(findall(groot, 'Type', 'figure'), oldFigs);
    if ~isempty(created)
        delete(created);
    end
    set(groot, 'DefaultFigureVisible', oldVis);
    oldStream.State = oldState;
    RandStream.setGlobalStream(oldStream);
    path(oldPath);
end

function words = routeWords(text)
    % Lower-case words of three or more letters, a plural "s" dropped, for
    % trialTasksFindTheirModule.
    words = regexp(lower(string(text)), '[a-z0-9]+', 'match');
    words = words(strlength(words) >= 3 & ~ismember(words, ...
        ["the" "and" "for" "with" "from" "any" "one" "set" "two" "see" "use"]));
    plural = endsWith(words, "s") & strlength(words) > 3;
    words(plural) = extractBefore(words(plural), strlength(words(plural)));
    words = unique(words);
end

function code = assertTrueLines(code)
    % A line "isequal(A, B)   % true" claims A equals B: run it as an assertion.
    code = regexprep(code, '^(\s*)(isequal\(.*\))\s*%\s*true\s*$', '$1assert($2)', ...
        'lineanchors', 'dotexceptnewline');
end
