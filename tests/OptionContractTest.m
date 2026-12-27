classdef OptionContractTest < matlab.unittest.TestCase
    %OptionContractTest - Every documented option rejects invalid values cleanly
    %   The cases are generated from functionSignatures.json: for each public
    %   entry and each name-value option with a declared type,
    %   testSupport.badOptionValues makes invalid values (wrong class, empty,
    %   NaN, Inf, below range, non-integer, non-member, matrix for a
    %   scalar, ...). Each entry is called with the minimal positional
    %   inputs listed in tests/fixtures/minimal_calls.json plus one invalid
    %   option. The call must error, and the identifier must come from
    %   argument validation (arguments blocks, MATLAB validators) or from
    %   PATworks itself (patworks:*). Internal-crash identifiers such as
    %   MATLAB:badsubscript or MATLAB:nonExistentField mean that an
    %   unchecked value reached internal code.
    %
    %   minimal_calls.json lists values that are legitimately accepted
    %   ("accepted") and current gaps ("knownBugs", recorded with
    %   assumeFail and passing once fixed). Deprecation warnings are not
    %   failures. Figures, the global random stream and the default figure
    %   visibility are restored after every case.
    %
    %   The option cases of the methods of patworks.app.Experiment and
    %   patworks.app.ResponseSurface share one window each (ctx.experiment,
    %   ctx.surface): a rejected value leaves a window as it is, and opening
    %   one for every value would take minutes. A static pick opens its
    %   window and closes it at once instead of waiting for the user.

    properties (TestParameter)
        OptionCase = testSupport.optionContractCases()
        Entry = OptionContractTest.callableEntries()
    end

    properties (SetAccess = private)
        Context
        Calls
        Accepted
        KnownBugs
    end

    methods (TestClassSetup)
        function buildInputs(testCase)
            visibility = get(groot, 'DefaultFigureVisible');
            set(groot, 'DefaultFigureVisible', 'off');
            testCase.addTeardown(@() set(groot, 'DefaultFigureVisible', visibility));
            state = rng;
            testCase.addTeardown(@() rng(state));
            before = findall(groot, 'Type', 'figure');
            testCase.addTeardown(@() OptionContractTest.closeNewFigures(before));
            testCase.Context = testSupport.optionContractContext();
            [testCase.Calls, testCase.Accepted, testCase.KnownBugs] = OptionContractTest.readCalls();
            testCase.Context.experiment = OptionContractTest.sharedWindow( ...
                @() patworks.app.Experiment(Visible="off"));
            testCase.Context.surface = OptionContractTest.sharedWindow( ...
                @() patworks.app.ResponseSurface(Visible="off"));
            hook = patworks.app.internal.AppWindow.pickHook(@(w) close(w));
            testCase.addTeardown(@() patworks.app.internal.AppWindow.pickHook(hook));
        end
    end

    methods (TestMethodSetup)
        function isolate(testCase)
            before = findall(groot, 'Type', 'figure');
            testCase.addTeardown(@() OptionContractTest.closeNewFigures(before));
            state = rng;
            testCase.addTeardown(@() rng(state));
        end
    end

    methods (Test)
        function invalidOptionValueIsRejected(testCase, OptionCase)
            c = OptionCase;
            testCase.assertTrue(isKey(testCase.Calls, char(c.Entry)), ...
                "No minimal call for " + c.Entry + " in tests/fixtures/minimal_calls.json.");
            call = testCase.Calls(char(c.Entry));
            if call.Skipped
                testCase.assumeFail("Skipped entry: " + call.Reason);
            end
            key = char(c.Key);
            [identifier, detail] = OptionContractTest.invoke(call, testCase.Context, c.Option, c.Value);
            accepted = isKey(testCase.Accepted, key);
            knownBug = isKey(testCase.KnownBugs, key);
            described = c.Key + " (value " + OptionContractTest.describe(c.Value) + ")";
            if ismissing(identifier)
                if accepted
                    return
                end
                if knownBug
                    testCase.assumeFail("Known bug: " + testCase.KnownBugs(key) + " [" + c.Key + "]");
                end
                testCase.verifyFail(described + " was accepted without an error.");
                return
            end
            [ok, reason] = OptionContractTest.isValidationIdentifier(identifier, call.Dummy);
            if ok
                return
            end
            if knownBug
                testCase.assumeFail("Known bug: " + testCase.KnownBugs(key) + " [" + c.Key + ...
                    ", " + identifier + "]");
            end
            testCase.verifyFail(described + " " + reason + ": " + identifier + newline + detail);
        end

        function minimalCallRuns(testCase, Entry)
            % The positional inputs in minimal_calls.json are valid on their
            % own, so a rejection above is caused by the option under test.
            call = testCase.Calls(char(Entry));
            [identifier, detail] = OptionContractTest.invoke(call, testCase.Context, "", []);
            testCase.verifyTrue(ismissing(identifier), ...
                "Minimal call of " + Entry + " failed: " + identifier + newline + detail);
        end

        function everyEntryWithOptionsHasAMinimalCall(testCase)
            [~, signatures] = testSupport.optionContractCases();
            withOptions = [signatures(arrayfun(@(s) ~isempty(s.Options), signatures)).Entry];
            listed = string(keys(testCase.Calls));
            testCase.verifyEmpty(setdiff(withOptions, listed), ...
                "Add these entries to tests/fixtures/minimal_calls.json (entries or skipped).");
            testCase.verifyEmpty(setdiff(listed, [signatures.Entry]), ...
                "minimal_calls.json lists entries that functionSignatures.json does not have.");
        end

        function exceptionsNameGeneratedCases(testCase)
            cases = struct2cell(testSupport.optionContractCases());
            generated = cellfun(@(c) c.Key, cases, 'UniformOutput', false);
            generated = [generated{:}];
            exceptions = [string(keys(testCase.Accepted)), string(keys(testCase.KnownBugs))];
            testCase.verifyEmpty(setdiff(exceptions, generated), ...
                "accepted/knownBugs in minimal_calls.json name cases that are no longer generated.");
            testCase.verifyEmpty(intersect(string(keys(testCase.Accepted)), ...
                string(keys(testCase.KnownBugs))), "A case is both accepted and a known bug.");
        end
    end

    methods (Static)
        function entries = callableEntries()
            % TestParameter: entries whose minimal call uses real inputs.
            [calls, ~, ~] = OptionContractTest.readCalls();
            entries = struct();
            names = string(keys(calls));
            for k = 1:numel(names)
                call = calls(char(names(k)));
                if call.Skipped || call.Dummy
                    continue
                end
                field = matlab.lang.makeValidName(char(replace(extractAfter(names(k), "patworks."), ".", "_")));
                entries.(field) = names(k);
            end
        end

        function [calls, accepted, knownBugs] = readCalls()
            root = fileparts(fileparts(mfilename('fullpath')));
            data = jsondecode(fileread(fullfile(root, 'tests', 'fixtures', 'minimal_calls.json')));
            calls = containers.Map('KeyType', 'char', 'ValueType', 'any');
            entries = OptionContractTest.asCell(data.entries);
            for k = 1:numel(entries)
                item = entries{k};
                call = struct('Entry', string(item.name), 'Args', {OptionContractTest.asStrings(item.args)}, ...
                    'Extra', {OptionContractTest.asStrings(item.extra)}, 'Dummy', logical(item.dummy), ...
                    'Skipped', false, 'Reason', "");
                calls(item.name) = call;
            end
            skipped = OptionContractTest.asCell(data.skipped);
            for k = 1:numel(skipped)
                calls(skipped{k}.name) = struct('Entry', string(skipped{k}.name), 'Args', {strings(1, 0)}, ...
                    'Extra', {strings(1, 0)}, 'Dummy', true, 'Skipped', true, ...
                    'Reason', string(skipped{k}.reason));
            end
            accepted = OptionContractTest.reasonMap(data.accepted);
            knownBugs = OptionContractTest.reasonMap(data.knownBugs);
        end
    end

    methods (Static, Access = private)
        function window = sharedWindow(make)
            % The window MAKE opens, or [] when it cannot open: then only the
            % cases of its methods fail, and minimalCallRuns of the window
            % itself says why.
            try
                window = make();
            catch
                window = [];
            end
        end

        function [identifier, detail] = invoke(call, ctx, option, value)
            % Call the entry; MISSING identifier when it does not error.
            args = cell(1, numel(call.Args));
            for k = 1:numel(call.Args)
                make = str2func("@(ctx) " + call.Args(k));
                args{k} = make(ctx);
            end
            extra = cell(1, 0);
            for k = 1:2:numel(call.Extra)
                if call.Extra(k) == option
                    continue
                end
                make = str2func("@(ctx) " + call.Extra(k + 1));
                extra = [extra, {char(call.Extra(k)), make(ctx)}]; %#ok<AGROW>
            end
            if strlength(option) > 0
                extra = [extra, {char(option), value}];
            end
            target = OptionContractTest.callTarget(call.Entry);
            identifier = string(missing);
            detail = "";
            try
                [~] = feval(target, args{:}, extra{:});
            catch problem
                identifier = string(problem.identifier);
                detail = string(problem.message);
            end
            if identifier == "MATLAB:TooManyOutputs"
                % An entry without outputs (patworks.app.Workbench.importData):
                % called again without asking for one.
                identifier = string(missing);
                detail = "";
                try
                    feval(target, args{:}, extra{:});
                catch problem
                    identifier = string(problem.identifier);
                    detail = string(problem.message);
                end
            end
        end

        function target = callTarget(entry)
            % Class methods (patworks.regression.PLS.predict) are called by
            % name and dispatch on the object passed first.
            % Static methods (patworks.app.WorkflowState.fromFile) are
            % called by their full name.
            parts = split(entry, ".");
            target = char(entry);
            className = char(strjoin(parts(1:end - 1), "."));
            if numel(parts) >= 3 && exist(className, 'class') == 8
                method = findobj(meta.class.fromName(className).MethodList, 'Name', char(parts(end)));
                if isempty(method) || ~method(1).Static
                    target = char(parts(end));
                end
            end
        end

        function [ok, reason] = isValidationIdentifier(identifier, dummyInputs)
            % The clean/crash rule is shared with ConformanceTest
            % (testSupport.isCleanError). With stub inputs only argument
            % validation may reject the option.
            reason = "";
            [~, kind] = testSupport.isCleanError(identifier);
            if kind == "validation" || any(identifier == ["patworks:parallel:InvalidNJobs", ...
                    "patworks:plot:Response"])
                ok = true;
                return
            end
            ok = kind == "patworks" && ~dummyInputs;
            if ok
                return
            end
            if strlength(identifier) == 0
                reason = "errored without an identifier";
            elseif kind == "crash"
                reason = "reached internal code unchecked (crash identifier)";
            elseif kind == "patworks"
                reason = "was not rejected by argument validation (the minimal call uses stub inputs)";
            else
                reason = "errored with a non-validation identifier";
            end
        end

        function label = describe(value)
            if isstruct(value)
                label = "struct";
            elseif iscell(value)
                label = "cell";
            elseif isempty(value)
                label = "[]";
            elseif isscalar(value) && (isnumeric(value) || islogical(value))
                label = string(num2str(value));
            elseif isstring(value) && isscalar(value)
                label = """" + value + """";
            else
                label = class(value) + " " + strjoin(string(size(value)), "x");
            end
        end

        function map = reasonMap(list)
            map = containers.Map('KeyType', 'char', 'ValueType', 'any');
            items = OptionContractTest.asCell(list);
            for k = 1:numel(items)
                map(items{k}.case) = string(items{k}.reason);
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

        function values = asStrings(value)
            if isempty(value)
                values = strings(1, 0);
            else
                values = reshape(string(value), 1, []);
            end
        end

        function closeNewFigures(before)
            figures = findall(groot, 'Type', 'figure');
            delete(figures(~ismember(figures, before)));
        end
    end
end
