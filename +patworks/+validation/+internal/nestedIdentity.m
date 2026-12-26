function message = nestedIdentity(data,checks)
    %nestedIdentity - Describe the first ID that occurs under more than one value of a factor above it
    %   MESSAGE = nestedIdentity(DATA,CHECKS) checks, for every row [INNER
    %   OUTER WITHIN] of the k-by-3 string array CHECKS, that each INNER ID
    %   occurs with one OUTER value only. INNER, OUTER and WITHIN are
    %   columns of the table DATA. With WITHIN "" an INNER ID is the same
    %   effect in the whole table; otherwise it is counted within each
    %   value of WITHIN, and the same ID under two values of WITHIN is two
    %   effects that may have different OUTER values. Rows with a missing
    %   INNER, OUTER or WITHIN value are ignored, and so are checks with a
    %   column that DATA does not have. MESSAGE is "" when every check
    %   passes, else a sentence naming the first reused ID.
    %
    %   The precision estimators number a Preparation ID within its
    %   material (level) and every other factor ID over the whole condition;
    %   within one material, equal IDs are the same physical effect.
    %   Preparation labels 1..3 reused on every day of one material
    %   therefore make "preparation 1 of day 1" and "preparation 1 of day
    %   2" one preparation, so pairs from different days count as sharing a
    %   preparation and every component is corrupted. Labels reused in two
    %   materials are kept apart by the estimators, whatever the days, so
    %   callers check Preparation within the material. Callers choose which
    %   factors are nested (a preparation may legitimately be scanned on
    %   two instruments, so Instrument and Analyst are not checked).
    message = "";
    names = string(data.Properties.VariableNames);
    for k = 1:size(checks,1)
        inner = checks(k,1); outer = checks(k,2); within = checks(k,3);
        needed = checks(k,checks(k,:)~="");
        if ~all(ismember(needed,names)), continue; end
        a = string(data.(inner)); b = string(data.(outer));
        c = repmat("",height(data),1);
        if within~="", c = string(data.(within)); end
        keep = ~ismissing(a) & ~ismissing(b) & ~ismissing(c);
        a = a(keep); b = b(keep); c = c(keep);
        if isempty(a), continue; end
        [labels,~,g] = unique(a);
        [~,~,h] = unique(b);
        [groups,~,m] = unique(c);
        [effects,~,e] = unique([g(:) m(:)],'rows');
        combos = unique([e(:) h(:)],'rows');
        counts = accumarray(combos(:,1),1);
        bad = find(counts>1,1);
        if ~isempty(bad)
            label = labels(effects(bad,1));
            place = ""; scope = "";
            if within~=""
                place = " of "+within+" """+groups(effects(bad,2))+"""";
                scope = " within one "+within;
            end
            message = inner+" ID """+label+""""+place+" occurs with more than one "+outer+ ...
                ". "+inner+" IDs must be unique across "+outer+" values"+scope+ ...
                " (the effects are nested); use compound IDs such as """+outer+"1-"+label+""".";
            return
        end
    end
end
