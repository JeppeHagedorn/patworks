function [aligned, note] = alignResponses(test, cal, r)
    %alignResponses - The test set with its responses matched to CAL's by name
    %   [T,NOTE] = alignResponses(TEST,CAL,R) returns TEST with one response
    %   column per response of CAL, in CAL's order and with CAL's names and
    %   units: each is the TEST response of the same name (case-insensitive),
    %   or NaN when TEST has none. When the responses of TEST or of CAL have
    %   no names of their own (the default "y", "y1", ...) they are matched
    %   by position, provided TEST has as many responses as CAL: without
    %   names the position is all there is. Call it before the default names
    %   are replaced (defaultLabels). NOTE says why response R has no test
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
    calUnnamed = q > 0 && isequal(cal.ResponseNames, defaultNames(q));
    unnamed = test.NumResponses == q && q > 0 && ...
        (calUnnamed || isequal(test.ResponseNames, defaultNames(q)));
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
    if calUnnamed
        name = "Response " + r;   % what the report calls an unnamed response
    end
    if test.NumResponses == 0
        note = "the test set has no reference values";
    elseif ~found(r) && calUnnamed
        note = "the calibration responses have no names and the test set has " + test.NumResponses + ...
            " responses (" + strjoin(test.ResponseNames, ", ") + ") against " + q + ...
            ", so they cannot be matched; name the responses of both sets (ResponseNames=)";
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
