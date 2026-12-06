function value = fastPLS1Tuning(name, newValue)
    %fastPLS1Tuning - Query or set an internal tuning constant of the batched PLS1 engines
    %   VALUE = fastPLS1Tuning(NAME) returns the constant NAME:
    %       "FoldLoopThreshold" - FoldGram (engine B) solves the folds one
    %           after another instead of in one pagemtimes batch when
    %           (selected columns) x (responses) exceeds this value. Default
    %           Inf: always batch. Both paths give the same results to
    %           round-off, so the value changes speed only;
    %           tests/FastPLS1TimingProbeTest.m prints both timings.
    %       "FilterGramPenalty" - flop-rate penalty of the sparse products of
    %           the linear-filter Gram transform D'GD against the threaded
    %           BLAS-3 Gram accumulation it replaces, used by the cost model
    %           of patworks.modelSelection.internal.intervalFoldGrams.
    %           Default 32: an estimate of how much slower a sparse
    %           product runs per flop than a threaded dense one. 0 takes
    %           the transform whenever it applies, Inf never. The transform
    %           is kept only where it reproduces the directly accumulated
    %           Gram matrix to 1e-13.
    %       "FoldGramAdvantage" - the interval searches and CARSSelector take
    %           fold Gram matrices (engine B) only when the modelled cost of
    %           the per-fold fits is more than this many times the modelled
    %           cost of the Gram route (foldGramWorthwhile). Default 2: a
    %           clear predicted win. With it no bundled study takes engine B
    %           there, in line with the timings on those studies (engine B
    %           0.55 to 2.0 times the speed of the per-fold fits). 0 always
    %           takes engine B, Inf never. permutationTest is not gated.
    %       "FoldFitOverhead" - fixed cost of one exact fold fit in flop
    %           equivalents, used by that cost model and to decide whether a
    %           plain interval search batches the folds of one window with
    %           engine A. Default 2e5: with it the cost model reproduces
    %           the same timings within a factor of about 1.6.
    %       "GramTolerance" - the interval searches and CARSSelector refit a
    %           fold exactly when the estimated relative error of its Gram
    %           route, eps * cond of the Lanczos tridiagonal matrix (largest
    %           over smallest score norm), exceeds this value. CARSSelector
    %           also refits a fold when the cancellation bound of its PRESS
    %           quadratic form (FoldGram, "Accuracy") exceeds it. Default
    %           1e-12 (the worst accepted error in the NumPy studies of
    %           the Gram route was 8.6e-13); Inf keeps only the rank and
    %           stability guards.
    %
    %   These are the shipped defaults. FoldGramAdvantage, FoldFitOverhead
    %   and GramTolerance were set from timings and accuracy studies on the
    %   bundled studies (tablets, beer, corn, glucose; December 2026, MATLAB
    %   R2026b), FoldLoopThreshold and FilterGramPenalty from estimates.
    %   None of them comes from a designed experiment, and all may be
    %   retuned. They decide which route computes a result, not the result:
    %   with the defaults the interval searches and CARSSelector fit fold
    %   by fold on every bundled study, and where engine B is taken, a fold
    %   whose estimated error exceeds GramTolerance is refitted on its rows.
    %   The timings, the cost model and the accuracy studies behind the
    %   defaults are in docs/design/FAST_PLS1_RESAMPLING.md, section 10
    %   ("First MATLAB timings", "Engine B gate", "Accuracy of the Gram
    %   route", "Linear-filter Gram transform").
    %
    %   SCOPE = fastPLS1Tuning(NAME, VALUE) sets the constant until SCOPE is
    %   cleared or goes out of scope (the previous value is then restored),
    %   as patworks.internal.fastPLS1 does for the engine switch;
    %   fastPLS1Tuning(NAME, VALUE) without an output sets it for the rest
    %   of the session. The values live in this function's memory only:
    %   they are never saved, and parallel workers keep their own defaults.
    %   This is a developer switch for the timing probe and the tests, not
    %   a user option.

    name = string(name);
    current = tuningState();
    if ~isscalar(name) || ~isfield(current, name)
        error('patworks:regression:UnknownTuning', ...
            ['Unknown tuning constant; use "FoldLoopThreshold", "FilterGramPenalty", ' ...
            '"FoldGramAdvantage", "FoldFitOverhead" or "GramTolerance".']);
    end
    if nargin < 2
        value = current.(name);
        return
    end
    if ~isnumeric(newValue) || ~isreal(newValue) || ~isscalar(newValue) || ...
            isnan(newValue) || newValue < 0
        error('patworks:regression:InvalidTuning', ...
            'A tuning constant must be one nonnegative number (Inf allowed).');
    end
    previous = current.(name);
    tuningState(name, double(newValue));
    value = [];
    if nargout > 0
        value = onCleanup(@() tuningState(name, previous));
    end
end

function state = tuningState(name, newValue)
    persistent constants
    if isempty(constants)
        constants = struct('FoldLoopThreshold', Inf, 'FilterGramPenalty', 32, ...
            'FoldGramAdvantage', 2, 'FoldFitOverhead', 2e5, 'GramTolerance', 1e-12);
    end
    if nargin > 0
        constants.(name) = newValue;
    end
    state = constants;
end
