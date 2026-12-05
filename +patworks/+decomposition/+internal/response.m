function Y = response(X, Y)
    %RESPONSE - Validate and orient supervised projection responses
    if isempty(Y)
        error('patworks:projection:MissingResponse', ...
            'This projection requires calibration responses Y.');
    end
    Y = patworks.internal.matrix(Y);
    if isvector(Y)
        Y = Y(:);
    end
    if size(Y, 1) ~= size(X, 1)
        error('patworks:projection:ResponseSize', ...
            'Y must contain one row per calibration spectrum.');
    end
    if size(X, 1) < 2
        error('patworks:projection:TooFewSamples', ...
            'At least two calibration samples are required.');
    end
end
