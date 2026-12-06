function deprecationWarning(owner, oldName, newName)
    %deprecationWarning - Warn once per session that a name is deprecated
    %   deprecationWarning(OWNER, OLD, NEW) issues the warning
    %   patworks:deprecated:<OLD> with the message "<OWNER>: <OLD> is
    %   deprecated; use <NEW>." the first time it is called for this OWNER
    %   and OLD in a MATLAB session; later calls are silent. Turn it off
    %   with warning('off', 'patworks:deprecated:<OLD>').
    %
    %   deprecationWarning("reset") forgets which warnings were issued
    %   (used by the tests).
    %
    %   See also patworks.internal.deprecatedOption
    arguments
        owner (1,1) string
        oldName (1,1) string = ""
        newName (1,1) string = ""
    end
    persistent issued
    if isempty(issued) || (nargin == 1 && owner == "reset")
        issued = strings(0, 1);
        if nargin == 1
            return
        end
    end
    key = owner + "." + oldName;
    if any(issued == key)
        return
    end
    issued(end+1, 1) = key;
    warning(char("patworks:deprecated:" + oldName), '%s', ...
        char(owner + ": " + oldName + " is deprecated; use " + newName + "."));
end
