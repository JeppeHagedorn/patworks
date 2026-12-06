function [aligned, note] = alignResponses(test, cal, r)
    %alignResponses - The test set with its responses matched to CAL's by name
    %   [T,NOTE] = alignResponses(TEST,CAL,R) returns TEST with one response
    %   column per response of CAL, in CAL's order and with CAL's names and
    %   units: each is the TEST response of the same name (case-insensitive),
    %   or NaN when TEST has none. Test responses without names of their own
    %   (the default "y", "y1", ...) are matched by position when TEST has as
    %   many responses as CAL. NOTE says why response R has no test
    %   reference values ("" when it has some), so the report can explain a
    %   missing RMSEP instead of leaving it out silently.
    note = "";
    aligned = test;
    if isempty(test)
        return
    end
    q = cal.NumResponses;
    n = test.NumSamples;
    Y = NaN(n, q);
    unnamed = test.NumResponses == q && q > 0 && isequal(test.ResponseNames, defaultNames(q));
    found = false(1, q);
    for j = 1:q
        k = find(lower(strip(test.ResponseNames)) == lower(strip(cal.ResponseNames(j))), 1);
        if isempty(k) && unnamed
            k = j;
        end
        if ~isempty(k)
            Y(:, j) = test.Y(:, k);
            found(j) = true;
        end
    end
    name = cal.ResponseNames(r);
    if test.NumResponses == 0
        note = "the test set has no reference values";
    elseif ~found(r)
        note = "the test set has no response named """ + name + """ (it has " + ...
            strjoin(test.ResponseNames, ", ") + ")";
    elseif ~any(isfinite(Y(:, r)))
        note = "the test set has no finite reference values of " + name;
    end
    aligned = patworks.SpectralData(test.X, Axis=test.Axis, AxisName=test.AxisName, ...
        AxisUnits=test.AxisUnits, Y=Y, ResponseNames=cal.ResponseNames, ...
        ResponseUnits=cal.ResponseUnits, Samples=test.Samples, Name=test.Name, ...
        Info=test.Info, Provenance=test.Provenance);
end

function names = defaultNames(q)
    % The names SpectralData gives responses that were not named.
    if q == 1
        names = "y";
    else
        names = "y" + string(1:q);
    end
end
