function [setting, code] = roundToNearest(space, code, step)
    %roundToNearest - Allowed setting on the steps that is closest to a given one
    %   [SETTING, CODE] = roundToNearest(SPACE, CODE, STEP) rounds a setting
    %   that does not come from a score. SPACE is the output of searchFactors,
    %   CODE one row in the coding of SPACE.Schema, and STEP the rounding step
    %   per factor from roundingStep, or [] for none. Of the multiples around
    %   the setting that keep the bounds and the condition the closest one is
    %   taken; differences count as a share of the range of a factor. SETTING is
    %   a one-row table with the factors of SPACE.Schema, and CODE its codes.
    %   When no multiple is allowed, or without steps, CODE stays as it is.
    %
    %   See also roundSetting, roundingStep, startRuns, gapRun
    if ~isempty(step)
        unit = patworks.doe.internal.processCoordinates(space.Schema, code);
        closeness = @(codes) -sum((patworks.doe.internal.processCoordinates( ...
            space.Schema, codes) - unit).^2, 2);
        [setting, rounded] = patworks.doe.internal.roundSetting( ...
            space.Schema, code, step, closeness, space.Constraint);
        if ~isempty(setting)
            code = rounded;
            return
        end
    end
    setting = space.Schema.decode(array2table(code, VariableNames=cellstr(space.Schema.Names)));
end
