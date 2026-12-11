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
    %       (tools/runSkillTrial.py records what a small model really reads).
    %
    %   See also testSupport.markdownBlocks, GuideExamplesTest

    properties (Constant)
        RouterBudget = 6500    % characters of SKILL.md (rules, template, routing table)
        ModuleBudget = 5000    % characters of one module
        SkillBudget = 60000    % characters of all files together
    end

    properties (TestParameter)
        File = SkillExamplesTest.runnableFiles()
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
            oldPath = path;
            oldVis = get(groot, 'DefaultFigureVisible');
            oldFigs = findall(groot, 'Type', 'figure');
            oldStream = RandStream.getGlobalStream();
            oldState = oldStream.State;
            set(groot, 'DefaultFigureVisible', 'off');
            testCase.addTeardown(@() restoreSession(oldPath, oldVis, oldFigs, oldStream, oldState));
            % Examples write figures and reports to the current folder.
            testCase.applyFixture(matlab.unittest.fixtures.WorkingFolderFixture);

            [code, numbers, skipped] = testSupport.markdownBlocks(fullfile(testCase.Skill, File));
            code = assertTrueLines(code);
            [failures, seconds] = testSupport.runMarkdownBlocks(code, numbers);
            fprintf("%s: ran %d blocks in %.0f s, skipped %d, %d failed\n", ...
                File, numel(code), sum(seconds), skipped, numel(failures));
            testCase.verifyEmpty(failures, File + ":" + newline + strjoin(failures, newline));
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

        function appModulesCheckTheirResultsAgainstTheCode(testCase)
            % The app modules run headless, and their "isequal(...)   % true"
            % lines (the result of a window against its generated code)
            % are asserted when examplesRun runs them.
            for module = ["references/apps.md", "references/apps-modelling.md"]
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
            files = SkillExamplesTest.skillFiles();
            total = 0;
            for k = 1:numel(files)
                % Characters with Unix line ends, so a Windows checkout counts the same.
                count = strlength(regexprep(string(fileread(fullfile(testCase.Skill, files(k)))), '\r\n', '\n'));
                total = total + count;
                budget = testCase.ModuleBudget;
                if files(k) == "SKILL.md"
                    budget = testCase.RouterBudget;
                end
                testCase.verifyLessThanOrEqual(count, budget, ...
                    sprintf("%s has %d characters; its budget is %d. Move rare material to another module.", ...
                    files(k), count, budget));
            end
            testCase.verifyLessThanOrEqual(total, testCase.SkillBudget);
            % A task reads the router and one module, rarely two.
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

function code = assertTrueLines(code)
    % A line "isequal(A, B)   % true" claims A equals B: run it as an assertion.
    code = regexprep(code, '^(\s*)(isequal\(.*\))\s*%\s*true\s*$', '$1assert($2)', ...
        'lineanchors', 'dotexceptnewline');
end
