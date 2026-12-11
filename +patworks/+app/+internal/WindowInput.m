classdef WindowInput
    %WindowInput - How an app window reads its data and writes the code that reads it again
    %   The windows share one way to take their input: no input opens a
    %   bundled data set; a patworks.SpectralData is split into its
    %   calibration rows and the other rows by its Role column (the rule
    %   of patworks.app.internal.calibrationRows); a numeric matrix is
    %   calibration rows. The generated code reads the data the same way,
    %   with the same lines in every window. These static helpers hold
    %   that rule once.
    %
    %   The caller's names come from inputname, which only the window's
    %   constructor (or pick) can call; codeName then decides whether such
    %   a name can be used in the code.
    %
    %   Methods (static):
    %       [D, BUNDLED] = orBundled(D, NAME) - D, or the bundled data set
    %                        NAME (patworks.datasets.load) when D is []
    %       loadLine(VAR, NAME) - "VAR = patworks.datasets.load(""NAME"");"
    %       codeName(NAME, FALLBACK) - NAME when it is a valid variable
    %                        name, else FALLBACK
    %       [ISCAL, ROLES, COHORT] = roles(D, PURPOSE) - calibration rows,
    %                        each row's role, and its cohort label
    %                        ("Calibration", "Test")
    %       [CAL, OTHER, OTHERROLES] = split(D, ISCAL, ROLES) - the
    %                        calibration rows and the other rows (D.role)
    %       sampleIDs(D)   - the SampleIDs as text, or "Sample k"
    %       splitLines(VAR, OTHERROLES) - the code that makes cal and test
    %                        from VAR
    %
    %   Example:
    %       W = patworks.app.internal.WindowInput;
    %       [d, bundled] = W.orBundled([], "beer");
    %       [isCal, roles] = W.roles(d, "the model is fitted on those rows");
    %       [cal, test, others] = W.split(d, isCal, roles);
    %       W.splitLines("data", others)
    %
    %   See also patworks.app.internal.calibrationRows,
    %       patworks.app.internal.scriptName

    methods (Static)
        function [data, bundled] = orBundled(data, name)
            %orBundled - DATA, or the bundled data set NAME when DATA is []
            bundled = isnumeric(data) && isempty(data);
            if bundled
                data = patworks.datasets.load(name);
            end
        end

        function line = loadLine(variable, name)
            %loadLine - The code line that loads the bundled data set NAME into VARIABLE
            line = string(variable) + " = patworks.datasets.load(""" + string(name) + """);";
        end

        function name = codeName(name, fallback)
            %codeName - NAME when it can name a variable in the code, else FALLBACK
            name = string(name);
            if strlength(name) == 0 || ~isvarname(name)
                name = string(fallback);
            end
        end

        function [isCal, roles, cohort] = roles(data, purpose)
            %roles - Calibration rows, each row's role and its cohort label
            %   The rule every window shares (blank roles are calibration;
            %   no calibration row is an error that names PURPOSE).
            [isCal, roles] = patworks.app.internal.calibrationRows(data, Purpose=purpose);
            cohort = upper(extractBefore(roles, 2)) + extractAfter(roles, 1);
        end

        function [cal, other, otherRoles] = split(data, isCal, roles)
            %split - The calibration rows and the other rows (in role order), [] when none
            cal = data;
            other = [];
            otherRoles = strings(1, 0);
            if any(~isCal)
                otherRoles = reshape(unique(roles(~isCal), 'stable'), 1, []);
                cal = data.role("calibration");
                other = data.role(otherRoles);
            end
        end

        function ids = sampleIDs(data)
            %sampleIDs - The SampleIDs as text, or "Sample k" when the data has none
            count = data.NumSamples;
            ids = "Sample " + string((1:count).');
            if ismember('SampleID', data.Samples.Properties.VariableNames)
                ids = string(data.Samples.SampleID);
            end
        end

        function lines = splitLines(variable, otherRoles)
            %splitLines - "cal = VAR.role(""calibration"");" and "test = VAR.role(...);"
            %   When VAR is itself named cal, the line that replaces cal
            %   comes last.
            roles = """" + otherRoles + """";
            if numel(roles) > 1
                roles = "[" + strjoin(roles, " ") + "]";
            end
            lines = ["cal = " + variable + ".role(""calibration"");", ...
                "test = " + variable + ".role(" + roles + ");"];
            if variable == "cal"
                lines = lines([2 1]);
            end
        end
    end
end
