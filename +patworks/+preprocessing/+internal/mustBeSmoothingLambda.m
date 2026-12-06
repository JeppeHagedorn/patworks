function mustBeSmoothingLambda(value)
    %mustBeSmoothingLambda - Validate a smoothing parameter: a number >= 0, "gcv" or "cv"
    %   Numeric values must be real, finite, non-negative scalars (callers
    %   that need a positive value check it themselves); text must be "gcv"
    %   or "cv" (any letter case).
    %
    %   See also patworks.preprocessing.WhittakerFilter,
    %   patworks.preprocessing.PSplineSmoother
    if isnumeric(value)
        if ~isscalar(value) || ~isreal(value) || ~isfinite(value) || value < 0
            error('patworks:preprocessing:InvalidLambda', ...
                'Lambda must be a finite non-negative number, "gcv" or "cv".');
        end
        return
    end
    if ~(ischar(value) || (isstring(value) && isscalar(value))) || ...
            ~any(strcmpi(string(value), ["gcv", "cv"]))
        error('patworks:preprocessing:InvalidLambda', ...
            'Lambda must be a finite non-negative number, "gcv" or "cv".');
    end
end
