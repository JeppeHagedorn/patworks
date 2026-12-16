function print = studyFingerprint(data, options)
    %studyFingerprint - SHA-256 fingerprints of a SpectralData for an exported study
    %   P = patworks.app.internal.studyFingerprint(D) returns the sizes of D
    %   (NumSamples, NumVariables, NumResponses) and SHA-256 digests of
    %   canonical bytes, never of a file:
    %       X        - the spectra as doubles, row after row
    %       Axis     - the axis values as doubles
    %       Y        - the responses as doubles, row after row (no
    %                  responses: the digest of the empty message)
    %       SampleID - the sample IDs as text joined by line feeds (UTF-8;
    %                  "<missing>" for a missing ID)
    %       Role     - Samples.Role the same way ("" without a Role column)
    %       Classes  - the class labels the same way (Classes=true and the
    %                  data has class labels; else "")
    %       RowX, RowY - one digest per row of X and of Y (Rows=true)
    %   Doubles are MATLAB's native little-endian bytes, so -0 and 0, or
    %   two NaN payloads, are different data.
    %
    %   Options:
    %       Rows    - also the digest of every row (default true)
    %       Classes - also the class labels (default false)
    %
    %   See also patworks.app.internal.studyHash,
    %       patworks.app.WorkflowState/exportStudy, patworks.app.replayStudy
    arguments
        data (1,1) patworks.SpectralData
        options.Rows (1,1) logical = true
        options.Classes (1,1) logical = false
    end
    n = data.NumSamples;
    X = double(data.X);
    Y = double(data.Y);
    if isempty(Y)
        Y = zeros(n, 0);
    end
    print = struct();
    print.NumSamples = n;
    print.NumVariables = data.NumVariables;
    print.NumResponses = size(Y, 2);
    print.X = hashDoubles(X.');
    print.Axis = hashDoubles(data.Axis);
    print.Y = hashDoubles(Y.');
    print.SampleID = hashText(string(data.SampleID));
    roles = strings(0, 1);
    if ismember('Role', data.Samples.Properties.VariableNames)
        roles = string(data.Samples.Role);
    end
    print.Role = hashText(roles);
    print.Classes = "";
    if options.Classes && data.hasClassLabels()
        try
            print.Classes = hashText(string(data.classLabels()));
        catch
            print.Classes = "";   % labels that cannot be read: the model stage names the problem
        end
    end
    print.RowX = strings(n, 1);
    print.RowY = strings(n, 1);
    if options.Rows
        for k = 1:n
            print.RowX(k) = hashDoubles(X(k, :));
            print.RowY(k) = hashDoubles(Y(k, :));
        end
    end
end

function value = hashDoubles(values)
    values = reshape(double(values), [], 1);
    if isempty(values)
        bytes = zeros(0, 1, 'uint8');
    else
        bytes = typecast(values, 'uint8');
    end
    value = patworks.app.internal.studyHash(bytes);
end

function value = hashText(values)
    values = reshape(string(values), 1, []);
    values(ismissing(values)) = "<missing>";
    bytes = zeros(0, 1, 'uint8');
    if ~isempty(values)
        joined = char(strjoin(values, newline));
        if ~isempty(joined)
            bytes = unicode2native(joined, 'UTF-8');
        end
    end
    value = patworks.app.internal.studyHash(bytes);
end
