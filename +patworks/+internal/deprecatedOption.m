function options = deprecatedOption(options, oldName, newName, owner, newDefault)
    %deprecatedOption - Map a deprecated name-value option onto its new name
    %   OPTIONS = deprecatedOption(OPTIONS, OLD, NEW, OWNER, NEWDEFAULT)
    %   resolves a renamed option of an arguments block. Declare the old
    %   name WITHOUT a default value (it is then absent from OPTIONS unless
    %   the caller passed it) and the new name with its usual default:
    %
    %       options.Seed (1,1) double = 0
    %       options.RandomState (1,1) double    % deprecated: no default
    %       ...
    %       options = patworks.internal.deprecatedOption(options, ...
    %           "RandomState", "Seed", "PCA", 0);
    %
    %   When OLD was passed, its value is moved to NEW, OLD is removed from
    %   OPTIONS, and the warning patworks:deprecated:<OLD> ("<OWNER>: <OLD>
    %   is deprecated; use <NEW>.") is issued once per session for this
    %   OWNER and OLD (patworks.internal.deprecationWarning). When NEW was
    %   also given, i.e. it differs from NEWDEFAULT, and the two values
    %   differ, the call errors with patworks:arguments:AliasConflict.
    %   When OLD was not passed, OPTIONS is returned unchanged.
    %
    %   OLD may be a string array of several deprecated names for one NEW;
    %   they are resolved in order.
    %
    %   See also patworks.internal.deprecationWarning
    arguments
        options (1,1) struct
        oldName string
        newName (1,1) string
        owner (1,1) string
        newDefault
    end
    for name = reshape(oldName, 1, [])
        if ~isfield(options, name)
            continue
        end
        value = options.(name);
        options = rmfield(options, name);
        if isfield(options, newName) && ~isequaln(options.(newName), newDefault) && ...
                ~isequaln(options.(newName), value)
            error('patworks:arguments:AliasConflict', ...
                '%s: %s and its deprecated alias %s were both given with different values; use %s only.', ...
                owner, newName, name, newName);
        end
        patworks.internal.deprecationWarning(owner, name, newName);
        options.(newName) = value;
    end
end
