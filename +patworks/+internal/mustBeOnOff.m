function mustBeOnOff(value)
    %mustBeOnOff - Validate an on/off switch: "on", "off", true, false or OnOffSwitchState
    %   mustBeOnOff(VALUE) accepts the text "on" or "off" (any case), a
    %   logical or numeric scalar 0/1, or a matlab.lang.OnOffSwitchState, as
    %   figure properties such as Visible do. Convert with onOff.
    %
    %   See also patworks.internal.onOff
    ok = false;
    if isa(value, 'matlab.lang.OnOffSwitchState')
        ok = isscalar(value);
    elseif (ischar(value) && (isrow(value) || isempty(value))) || (isstring(value) && isscalar(value))
        ok = any(strcmpi(string(value), ["on", "off"]));
    elseif (islogical(value) || isnumeric(value)) && isscalar(value)
        ok = isreal(value) && (value == 0 || value == 1);
    end
    if ~ok
        error('patworks:arguments:OnOff', ...
            'Value must be "on", "off", true, false or a matlab.lang.OnOffSwitchState.');
    end
end
