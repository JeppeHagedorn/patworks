function [isCal, roles] = calibrationRows(data, options)
    %calibrationRows - The calibration rows of a SpectralData, by one rule for every app window
    %   [ISCAL, ROLES] = patworks.app.internal.calibrationRows(D) returns a
    %   logical column, true for the rows the windows fit on, and the role
    %   of every row (string). Every window that reads a Role column uses
    %   this rule, so split structs handed from one window to another index
    %   the same rows:
    %
    %     - no Role column, or every Role blank: every row is calibration;
    %     - some Role blank and others given: an error
    %       (patworks:app:MissingRole), never a silent guess;
    %     - otherwise the rows with Role "calibration" (any letter case);
    %       none is an error (patworks:app:NoCalibration) unless
    %       Required=false, which then returns no calibration row.
    %
    %   Options:
    %       Required - a calibration row is required (default true)
    %       Purpose  - what is fitted on them, for the error message
    %                  (default "the window fits on those rows")
    %
    %   See also patworks.SpectralData/role, patworks.app.internal.defaultSplits

    arguments
        data (1,1) patworks.SpectralData
        options.Required (1,1) logical = true
        options.Purpose (1,1) string = "the window fits on those rows"
    end
    count = data.NumSamples;
    isCal = true(count, 1);
    roles = repmat("calibration", count, 1);
    samples = data.Samples;
    if ~ismember('Role', samples.Properties.VariableNames)
        return
    end
    given = reshape(string(samples.Role), [], 1);
    unset = ismissing(given) | strlength(given) == 0;
    if all(unset)
        return
    end
    if any(unset)
        error('patworks:app:MissingRole', ...
            'Rows %s have no Role: give every row one, or pass D.role("calibration").', ...
            strjoin(string(find(unset(:).')), ", "));
    end
    roles = given;
    isCal = lower(roles) == "calibration";
    if options.Required && ~any(isCal)
        error('patworks:app:NoCalibration', ...
            'No row has Role "calibration": %s.', options.Purpose);
    end
end
