function message = nestedIdentity(data,checks)
    %nestedIdentity - Describe the first ID that occurs under more than one value of a factor above it
    %   MESSAGE = nestedIdentity(DATA,CHECKS) checks, for every row [INNER
    %   OUTER] of the k-by-2 string array CHECKS whose columns are both in
    %   the table DATA, that each INNER ID occurs with one OUTER value only.
    %   Rows with a missing INNER or OUTER value are ignored. MESSAGE is ""
    %   when every check passes, else a sentence naming the first reused ID.
    %
    %   The precision estimators number a Preparation ID within its
    %   material (level) and every other factor ID over the whole condition;
    %   within one material, equal IDs are the same physical effect.
    %   Preparation labels 1..3 reused on every day therefore make
    %   "preparation 1 of day 1" and "preparation 1 of day 2" one
    %   preparation, so pairs from different days count as sharing a
    %   preparation and every component is corrupted. Callers choose which
    %   factors are nested (a preparation may legitimately be scanned on
    %   two instruments, so Instrument and Analyst are not checked).
    %   The material is not considered: labels reused in two materials that
    %   were measured on different days are reported too, although the
    %   estimators would keep those preparations apart.
    message = "";
    names = string(data.Properties.VariableNames);
    for k = 1:size(checks,1)
        inner = checks(k,1); outer = checks(k,2);
        if ~all(ismember([inner outer],names)), continue; end
        a = string(data.(inner)); b = string(data.(outer));
        keep = ~ismissing(a) & ~ismissing(b);
        a = a(keep); b = b(keep);
        if isempty(a), continue; end
        [labels,~,g] = unique(a);
        [~,~,h] = unique(b);
        combos = unique([g(:) h(:)],'rows');
        counts = accumarray(combos(:,1),1);
        bad = find(counts>1,1);
        if ~isempty(bad)
            message = inner+" ID """+labels(bad)+""" occurs with more than one "+outer+ ...
                ". "+inner+" IDs must be unique across "+outer+" values (the effects are nested); "+ ...
                "use compound IDs such as """+outer+"1-"+labels(bad)+""".";
            return
        end
    end
end
