function seeds = recordedSeeds(results)
    %recordedSeeds - Random seeds recorded in result structs, as text
    %   S = recordedSeeds(RESULTS) looks in each field of the struct
    %   RESULTS (e.g. CrossValidation, Search, Bootstrap) for a Seed,
    %   RandomState or RandomSeed field, at the top level or in its
    %   Execution or Options struct, and returns lines such as
    %   "Bootstrap: Seed = 2026". Empty when none is recorded.
    seeds = strings(0, 1);
    names = string(fieldnames(results));
    for k = 1:numel(names)
        value = results.(names(k));
        if ~isstruct(value) || isempty(value)
            continue
        end
        value = value(1);
        places = {value};
        for inner = ["Execution", "Options"]
            if isfield(value, inner) && isstruct(value.(inner)) && ~isempty(value.(inner))
                nested = value.(inner);
                places{end+1} = nested(1); %#ok<AGROW>
            end
        end
        for p = 1:numel(places)
            for field = ["Seed", "RandomState", "RandomSeed"]
                if isfield(places{p}, field)
                    seed = places{p}.(field);
                    if (isnumeric(seed) || isstring(seed)) && isscalar(seed)
                        seeds(end+1, 1) = names(k) + ": " + field + " = " + string(seed); %#ok<AGROW>
                        break   % Seed first; RandomState is its older name
                    end
                end
            end
        end
    end
    seeds = unique(seeds, 'stable');
end
