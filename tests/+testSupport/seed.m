function value = seed(base)
    %seed - Test data seed shifted by the seed-sweep offset
    %   VALUE = testSupport.seed(BASE) returns BASE plus the integer in the
    %   environment variable PATWORKS_TEST_SEED_OFFSET (0 when unset or
    %   empty), for use as RandStream('mt19937ar','Seed',testSupport.seed(113))
    %   in tests tagged 'Stochastic'. With the default offset the test sees
    %   exactly the numbers it always did; tools/seedSweep.m reruns the
    %   tagged tests with offsets 0..19 to find assertions that hold only for
    %   one lucky draw.
    %
    %   See also tools/seedSweep.m
    arguments
        base (1,1) double {mustBeInteger, mustBeNonnegative}
    end
    offset = 0;
    raw = strtrim(string(getenv('PATWORKS_TEST_SEED_OFFSET')));
    if strlength(raw) > 0
        offset = str2double(raw);
        if ~(isfinite(offset) && offset >= 0 && offset == fix(offset))
            error('testSupport:SeedOffset', ...
                'PATWORKS_TEST_SEED_OFFSET must be a nonnegative integer, not "%s".', raw);
        end
    end
    value = base + offset;
end
