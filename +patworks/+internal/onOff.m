function text = onOff(value)
    %onOff - Convert an on/off switch to the string "on" or "off"
    %   TEXT = onOff(VALUE) returns "on" or "off" for any value that
    %   mustBeOnOff accepts ("on"/"off" in any case, true/false, 1/0 or a
    %   matlab.lang.OnOffSwitchState).
    %
    %   See also patworks.internal.mustBeOnOff
    patworks.internal.mustBeOnOff(value);
    if isa(value, 'matlab.lang.OnOffSwitchState')
        value = logical(value);
    end
    if islogical(value) || isnumeric(value)
        if value
            text = "on";
        else
            text = "off";
        end
    else
        text = lower(string(value));
    end
end
