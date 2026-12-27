function plan=design(schema,options)
    %design - Plan experiments (factorial, screening, response surface, mixture, optimal)
    %   PLAN = patworks.doe.design(SCHEMA, Family=F) generates the runs of a
    %   designed experiment for the factors in the FactorSchema SCHEMA and
    %   returns them with stable run IDs and a randomized execution order. Use
    %   it to plan new experiments; use patworks.modelSelection.selectSamples
    %   to choose rows from samples you already have.
    %
    %   Inputs:
    %       SCHEMA - patworks.doe.FactorSchema
    %
    %   Options:
    %       Family        - how the runs are chosen (default "full-factorial"):
    %                       "full-factorial": numeric Levels or the two bounds,
    %                         crossed with all category labels
    %                       "plackett-burman": two levels in 8, 12, ..., 48
    %                         runs for up to 47 factors; finds main effects
    %                       "definitive-screening": three levels in about twice
    %                         as many runs as factors, 3 to 50 factors; finds
    %                         main effects and curvature
    %                       "fractional-factorial": two levels, needs
    %                         Generators
    %                       "central-composite": inside the bounds, see
    %                         CompositeType; 2 or more factors
    %                       "box-behnken": 3 or more factors; add CenterPoints
    %                         for a quadratic model
    %                       "mixture": the settings of each mixture group, see
    %                         MixturePoints, crossed with the other factors
    %                       "latin-hypercube": spreads NumRuns runs over the
    %                         ranges of continuous factors
    %                       "d-optimal": the NumRuns runs that estimate the
    %                         model terms best
    %                       "i-optimal": the NumRuns runs with the lowest
    %                         prediction variance, averaged over the feasible
    %                         region
    %       NumRuns       - total number of runs, including ForcedRuns,
    %                       replicates and CenterPoints (default [] = the size
    %                       the family gives; a fixed-size family must match).
    %                       "plackett-burman" takes the size that is left
    %       Replicates    - repeat the generated runs K times (default 1);
    %                       forced and center runs are not repeated
    %       CenterPoints  - number of center runs added (default 0)
    %       ForcedRuns    - table of physical runs that must be included
    %       Randomize     - randomize the execution order (default true)
    %       Seed          - seed of the local random stream (default 2300);
    %                       the global RNG is not touched
    %       Blocks        - one block label per run in standard order (default
    %                       one block); randomization stays inside each block.
    %                       Blocks are, for example, days or lots of material
    %       BlockEffects  - how the plan allows for differences between Blocks:
    %                       "none" (default): not at all, they only restrict the
    %                         execution order
    %                       "fixed": conclusions are about these blocks
    %                       "random": the blocks are a sample (five or more) and
    %                         a new one has to be predicted
    %       BlockVarianceRatio - "random" blocks: assumed variance between
    %                       blocks divided by the run-to-run variance (default 1)
    %       HardToChange  - names of factors that are costly to change. Runs
    %                       with the same setting are done together within each
    %                       block. Alone it changes only the execution order;
    %                       with NumWholePlots or WholePlots it gives a
    %                       split-plot design (default none)
    %       NumWholePlots - optimal families: how many times the HardToChange
    %                       factors are set (default []). The runs are chosen for
    %                       that number of whole plots, see Notes
    %       WholePlots    - instead of NumWholePlots, and for the other families
    %                       except "latin-hypercube": one whole-plot label per
    %                       run in standard order (default []). The runs of a
    %                       whole plot must have one HardToChange setting
    %       WholePlotVarianceRatio - assumed variance between whole plots divided
    %                       by the run-to-run variance (default 1). The best plan
    %                       hardly depends on it
    %       ConstraintFcn - @(runs) logical column; keeps feasible candidates.
    %                       Also called on tables of sampled settings, see
    %                       Notes
    %       PredictionRuns - table of physical settings at which the plan should
    %                       predict well (default: the whole feasible region).
    %                       "i-optimal" averages the prediction variance over
    %                       them, and Diagnostics reports it there for every
    %                       family. A repeated row counts as often as it is
    %                       listed; at most MaxCandidates rows
    %       Model         - "linear" (default), "interactions", "quadratic" or
    %                       "purequadratic" (linear terms and squares): the
    %                       model used for the optimal families and the
    %                       diagnostics
    %       Terms         - explicit exponent matrix over the basis (see
    %                       modelMatrix) instead of Model
    %       PotentialTerms - "d-optimal" without whole plots or BlockEffects:
    %                       terms that are only possible, next to those of the
    %                       model (default none). "interactions", "quadratic" or
    %                       "purequadratic" (all terms of that model which Model
    %                       leaves out), or an exponent matrix like Terms. The
    %                       plan keeps them out of the way of the model terms;
    %                       it does not promise to estimate them, see Notes
    %       PriorSD       - how large a potential term may be: standard deviation
    %                       of its effect over its whole range, divided by the
    %                       run-to-run standard deviation (default 1; 0.01 to 10)
    %       Candidates    - table of physical candidate runs for the optimal
    %                       families (default: 3 levels per continuous factor
    %                       crossed with category levels and the settings of
    %                       MixturePoints)
    %       AvoidDuplicates - optimal families: pick each setting at most once,
    %                       and none that is already in the forced or center
    %                       runs (default [] = true; false for a plan with whole
    %                       plots or BlockEffects, which needs repeated runs)
    %       NumStarts     - optimal families and maximin hypercubes: random
    %                       starts of the search (default 10); more starts can
    %                       find a better plan
    %       ProgressFcn   - optimal families: function called after every pass
    %                       of the search, STOP = F(INFO). INFO is a struct with
    %                       Start (number of the random start), NumStarts, Phase
    %                       ("d", or "i" for the second part of an "i-optimal"
    %                       search) and Pass (number of the pass in this phase).
    %                       Return false to go on. F must return a value: a
    %                       function without an output, such as
    %                       @(info) disp(info.Pass), raises MATLAB's own error
    %                       about too many output arguments. true ends the call
    %                       with the error patworks:doe:SearchStopped and no plan
    %                       is made: a stopped search could not be repeated from
    %                       its options. F does not change the plan. The other
    %                       families ignore it (default none)
    %       MixturePoints - settings of each mixture group for "mixture" and
    %                       the optimal families. "lattice": fractions that are
    %                       multiples of 1/MixtureDegree, inside the bounds.
    %                       "vertices": the corners of the bounded region, the
    %                       centroids of its edges and two-dimensional faces,
    %                       and the overall centroid (at most 14 parts).
    %                       "simplex-centroid": all equal blends of one, two,
    %                       ... parts, when no upper bound cuts the simplex.
    %                       "auto" (default): the lattice for "mixture"; for
    %                       the optimal families the vertices of groups with
    %                       bounds, and the lattice for free parts or when
    %                       MixtureDegree is given
    %       MixtureDegree - resolution of the simplex lattice (default [] = 3)
    %       FakeFactors   - "definitive-screening": columns left free in the
    %                       construction (default [] = 2). They give degrees of
    %                       freedom for the error next to linear terms and
    %                       squares; 0 gives the smallest plan
    %       FoldOver      - "plackett-burman": also run every setting with all
    %                       factors reversed (default false). It doubles the
    %                       runs and clears main effects of two-factor
    %                       interactions
    %       HypercubeCriterion - "latin-hypercube": "random" (default) or
    %                       "maximin", which spreads the runs so that the
    %                       closest two are far apart (up to 300 runs)
    %       Generators    - "fractional-factorial": generators, one word per
    %                       factor, e.g. "a b ab": letters name the base
    %                       factors (a-z, then A-Z), a word is the product of
    %                       its letters, a leading "-" changes its sign
    %       CompositeType - "faced" (default; axial points on the faces of the
    %                       cube) or "inscribed" (axial points on the bounds,
    %                       cube shrunk by 2^(p/4) for p factors; rotatable).
    %                       With 2 or 4 factors "inscribed" needs at least one
    %                       center point (CenterPoints) for a quadratic model
    %       MaxCandidates - cap on generated or supplied candidates
    %                       (default 50000)
    %
    %   Result (struct):
    %       PhysicalRuns, CodedRuns - one row per run, in standard order
    %       RunIDs        - "RUN-000001", ... identifying each row
    %       RunOrder      - execution order (permutation of the rows)
    %       Blocks, RunTypes ("forced", "design", "center"),
    %       ReplicateGroup, ReplicateIndex
    %       WholePlots    - number of the whole plot of each run, to be given to
    %                       fitResponseSurface. [] without HardToChange, and
    %                       with HardToChange alone when Randomize=false
    %       ErrorStructure - what the criterion and Diagnostics assume:
    %                       Structured (false: independent runs), BlockEffects
    %                       and the two variance ratios
    %       Model, Terms, ModelInfo - the stated model (see modelMatrix)
    %       PotentialTerms - only with that option: Terms, TermNames, PriorSD
    %       Diagnostics   - patworks.doe.diagnostics of the plan
    %       Region        - what defines the region the plan should predict
    %                       well in: ConstraintFcn, PredictionRuns,
    %                       MixtureDegree and FallbackRuns (candidates, stored
    %                       only when the region cannot be described otherwise)
    %       Provenance    - family, engine, seed, rejected candidate count, ...;
    %                       for a fractional factorial also Confounding
    %                       (table: alias chain of every main effect and
    %                       two-factor interaction), DefiningRelation and
    %                       Resolution; for an optimal plan Search, for
    %                       "plackett-burman" and "definitive-screening"
    %                       Screening, for mixtures MixturePoints and for a
    %                       maximin hypercube MinDistance (see Notes)
    %
    %   Notes:
    %       ConstraintFcn can remove factorial corners and destroy balance;
    %       check Provenance.RejectedCandidateCount and Diagnostics.
    %
    %       A whole plot is a group of runs made after the HardToChange factors
    %       were set once. Set these factors anew at the start of every whole
    %       plot, also when the setting does not change: without that two whole
    %       plots are one. Every whole plot carries its own error, so a
    %       hard-to-change factor is judged against the variation between whole
    %       plots. Aim for a Diagnostics.WholePlotDegreesOfFreedom of 3 or more;
    %       with 0 the plan warns (patworks:doe:ErrorDegreesOfFreedom) and
    %       fitResponseSurface refuses the analysis. HardToChange alone makes one
    %       whole plot per setting and block, which usually leaves 0.
    %
    %       With whole plots or BlockEffects the optimal families maximize
    %       det(X'*inv(V)*X), or minimize the average prediction variance that
    %       goes with it, where V holds the assumed variances. The search
    %       exchanges single runs and the settings of whole plots and repeats
    %       runs where that helps, so Replicates must be 1. NumWholePlots divides
    %       the runs evenly: more whole plots go to larger blocks, and forced
    %       and center runs with one setting share a whole plot. That is an
    %       assumption about forced runs that are still to be made
    %       (Provenance.AssumedForcedWholePlots). To extend an experiment that
    %       was done, give WholePlots labels for all runs, the old ones first,
    %       and put old and new runs in different Blocks. For the other families
    %       the options do not change the runs, only their order and Diagnostics.
    %       With Randomize=false such a plan is ordered by block, whole plot and
    %       standard order; every other plan stays in standard order.
    %
    %       The optimal families use a modified Fedorov exchange: from NumStarts
    %       random starts it swaps runs for better candidates until no swap
    %       helps. "d-optimal" makes det(X'*X) large; "i-optimal" continues
    %       from that plan and lowers Diagnostics.AveragePredictionVariance.
    %       Neither result is a certified optimum. Provenance.Search holds the
    %       criterion and its value for the selected runs (before Replicates),
    %       what each start reached relative to the best (StartEfficiency; if
    %       few are near 1, raise NumStarts), Passes, Exchanges, Converged,
    %       RidgeStarts, FailedStarts and CandidateCondition. It is absent when
    %       forced and center runs fill the budget. The same Seed gives the
    %       same plan within one version of PATworks.
    %
    %       With PotentialTerms the search makes det(X'*X + K) large (DuMouchel
    %       and Jones, 1994). X holds the model terms and the potential terms, K
    %       is diagonal: 1/PriorSD^2 for a potential term, 0 for a model term.
    %       NumRuns only has to cover the model. Model, the prediction variances
    %       and all other results concern the stated model alone, as if the
    %       potential terms were zero. Diagnostics.PotentialTerms says for every
    %       potential term whether the runs can estimate it, alone or together
    %       with the others, and how much it shifts a model term when it is left
    %       out; aliasMatrix(PLAN, Omitted="potential") has all shifts. Fit
    %       Model first, and add a potential term only if it is estimable.
    %
    %       Potential terms are adjusted for the model over the settings the plan
    %       can use and divided by their range there. All labels of a category
    %       and all parts of a mixture are treated alike, so an exponent matrix
    %       must hold a complete set of them and the terms of lower order must be
    %       present. For the curvature of a mixture use "quadratic": the
    %       products without the squares would depend on the order of the parts.
    %       Forced and center runs count in X. Replicates multiply X'*X only.
    %       Blocks and HardToChange may be given as long as they only restrict
    %       the execution order. "i-optimal" is refused, because its criterion is
    %       the prediction variance of the stated model.
    %       Provenance.Search.CriterionValue is log(det(X'*X + K)/Replicates^T),
    %       with T the number of columns of X. X then holds a potential effect of
    %       a category with one column per label, and that of a mixture with one
    %       column per part or per pair of parts.
    %
    %       With a ConstraintFcn or bounded mixture parts the feasible region is
    %       described by a sample (see diagnostics): ConstraintFcn is then
    %       called on tables of at most 20000 rows, fewer than 240000 rows in
    %       all. PredictionRuns avoids those calls. For "i-optimal" the warning
    %       patworks:doe:PredictionRegion says when the region could only be
    %       described by discrete settings, or spans fewer terms than the model.
    %
    %       Screening families, fractional factorials included, take continuous
    %       factors and categorical factors with two labels. A
    %       definitive-screening plan keeps main effects clear of all squares
    %       and two-factor interactions. Fit it with Model="purequadratic";
    %       "quadratic" can be fitted for few factors only. Its
    %       Provenance.Screening holds the Order of the construction, the
    %       SpareColumns and the largest correlations between factors and
    %       between squares, over all runs of the plan. For "plackett-burman"
    %       it holds BaseRuns, FoldOver, SpareColumns, MaxAliasCoefficient (the
    %       largest share of a two-factor interaction in a main effect) and
    %       AliasStatement, the same in words. Both describe the generated runs,
    %       before ConstraintFcn removes any and before forced and center runs
    %       are added. aliasMatrix gives the full table for the final plan and
    %       designPower the effects a plan can detect.
    %
    %       The "auto" vertices leave out face centroids, then edge centroids,
    %       when the candidates would exceed MaxCandidates. When a ConstraintFcn
    %       or the model rules them out, the lattice is used.
    %       Provenance.MixturePoints says what each mixture group got:
    %       "lattice", "simplex-centroid", "vertices", "vertices+edges" or
    %       "vertices+edges+faces". ConstraintFcn removes settings; it adds none
    %       on its own boundary.
    %
    %       MinDistance is the smallest distance between two generated runs on
    %       the coded scale. A maximin hypercube of more than 100 runs can take
    %       a minute.
    %
    %       FoldOver, FakeFactors, HypercubeCriterion="maximin", MixturePoints
    %       and PotentialTerms raise patworks:doe:FamilyOption with a family that
    %       does not use them.
    %
    %       Fractional-factorial, central-composite and Box-Behnken rows are in
    %       standard order with the first factor changing slowest. A
    %       Box-Behnken plan, and an inscribed composite with 2 or 4 factors,
    %       need at least one center point to fit a quadratic model: all their
    %       other runs lie at one distance from the center. Confounding,
    %       DefiningRelation and Resolution describe the generated fraction,
    %       before constraints and forced runs (see RejectedCandidateCount and
    %       ForcedRunCount).
    %
    %   References:
    %       McKay, M.D., Beckman, R.J. and Conover, W.J. (1979). A comparison of
    %         three methods for selecting values of input variables in the
    %         analysis of output from a computer code. Technometrics 21, 239-245
    %         (Latin hypercube).
    %       Johnson, M.E., Moore, L.M. and Ylvisaker, D. (1990). Minimax and
    %         maximin distance designs. J. Stat. Planning and Inference 26,
    %         131-148.
    %       Morris, M.D. and Mitchell, T.J. (1995). Exploratory designs for
    %         computational experiments. J. Stat. Planning and Inference 43,
    %         381-402 (maximin search).
    %       Scheffe, H. (1958). Experiments with mixtures. J. R. Stat. Soc. B
    %         20, 344-360 (simplex lattice).
    %       Scheffe, H. (1963). The simplex-centroid design for experiments with
    %         mixtures. J. R. Stat. Soc. B 25, 235-263.
    %       McLean, R.A. and Anderson, V.L. (1966). Extreme vertices design of
    %         mixture experiments. Technometrics 8, 447-454.
    %       Plackett, R.L. and Burman, J.P. (1946). The design of optimum
    %         multifactorial experiments. Biometrika 33, 305-325.
    %       Jones, B. and Nachtsheim, C.J. (2011). A class of three-level
    %         designs for definitive screening in the presence of second-order
    %         effects. J. Quality Technology 43, 1-15.
    %       Jones, B. and Nachtsheim, C.J. (2013). Definitive screening designs
    %         with added two-level categorical factors. J. Quality Technology
    %         45, 121-129.
    %       Finney, D.J. (1945). The fractional replication of factorial
    %         arrangements. Annals of Eugenics 12, 291-301.
    %       Box, G.E.P. and Hunter, J.S. (1961). The 2^(k-p) fractional
    %         factorial designs. Technometrics 3, 311-351 and 449-458.
    %       Box, G.E.P. and Wilson, K.B. (1951). On the experimental attainment
    %         of optimum conditions. J. R. Stat. Soc. B 13, 1-45 (central
    %         composite).
    %       Box, G.E.P. and Hunter, J.S. (1957). Multi-factor experimental
    %         designs for exploring response surfaces. Ann. Math. Statist. 28,
    %         195-241 (rotatable, inscribed composite).
    %       Box, G.E.P. and Behnken, D.W. (1960). Some new three level designs
    %         for the study of quantitative variables. Technometrics 2, 455-475.
    %       Fedorov, V.V. (1972). Theory of Optimal Experiments. Academic Press
    %         (exchange of runs).
    %       Cook, R.D. and Nachtsheim, C.J. (1980). A comparison of algorithms
    %         for constructing exact D-optimal designs. Technometrics 22,
    %         315-324 (modified Fedorov exchange).
    %       DuMouchel, W. and Jones, B. (1994). A simple Bayesian modification of
    %         D-optimal designs to reduce dependence on an assumed model.
    %         Technometrics 36, 37-47 (PotentialTerms).
    %       Hardin, R.H. and Sloane, N.J.A. (1993). A new approach to the
    %         construction of optimal designs. J. Stat. Planning and Inference
    %         37, 339-369 (I-optimal designs).
    %       Goos, P. and Jones, B. (2011). Optimal Design of Experiments. Wiley
    %         (when to choose D- or I-optimal).
    %       Goos, P. and Vandebroek, M. (2003). D-optimal split-plot designs
    %         with given numbers and sizes of whole plots. Technometrics 45,
    %         235-245.
    %       Jones, B. and Goos, P. (2012). I-optimal versus D-optimal split-plot
    %         response surface designs. J. Quality Technology 44, 85-101.
    %       Atkinson, A.C. and Donev, A.N. (1989). The construction of exact
    %         D-optimum experimental designs with application to blocking
    %         response surface designs. Biometrika 76, 515-526 (fixed blocks).
    %
    %   Example:
    %       factors = patworks.doe.FactorSchema(["Temperature","pH"], Bounds=[20 80; 4 8], Units=["degC",""]);
    %       plan = patworks.doe.design(factors, Family="full-factorial", Replicates=2, Seed=42);
    %       sheet = patworks.doe.planRunSheet(plan)
    %       patworks.plot.designSpace(plan);
    %
    %       % Six factors in 17 runs, main effects and curvature
    %       factors = patworks.doe.FactorSchema("X" + (1:6));
    %       plan = patworks.doe.design(factors, Family="definitive-screening", Model="purequadratic");
    %       plan.Diagnostics.ResidualDegreesOfFreedom
    %
    %       % Temperature is hard to change: 28 runs, set it seven times
    %       factors = patworks.doe.FactorSchema(["Temperature","pH","Flow"], Bounds=[20 80; 4 8; 1 5]);
    %       plan = patworks.doe.design(factors, Family="i-optimal", Model="quadratic", NumRuns=28, ...
    %           HardToChange="Temperature", NumWholePlots=7, Seed=1);
    %       plan.Diagnostics.WholePlotDegreesOfFreedom
    %
    %       % Six factors in 12 runs; two-factor interactions are possible
    %       factors = patworks.doe.FactorSchema("X" + (1:6));
    %       plan = patworks.doe.design(factors, Family="d-optimal", NumRuns=12, ...
    %           PotentialTerms="interactions", Seed=1);
    %       plan.Diagnostics.PotentialTerms
    %
    %   See also FactorSchema, planRunSheet, diagnostics, aliasMatrix, designPower, fitResponseSurface, patworks.plot.designSpace
    arguments
        schema (1,1) patworks.doe.FactorSchema
        options.Family {mustBeTextScalar,mustBeMember(options.Family, ...
            ["full-factorial","fractional-factorial","plackett-burman", ...
            "definitive-screening","central-composite","box-behnken", ...
            "latin-hypercube","d-optimal","i-optimal","mixture"])} = "full-factorial"
        options.NumRuns = []
        options.Replicates (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 1
        options.CenterPoints (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative} = 0
        options.ForcedRuns {mustBeA(options.ForcedRuns,'table')} = table()
        options.Candidates {mustBeA(options.Candidates,'table')} = table()
        options.ConstraintFcn = []
        options.PredictionRuns {mustBeA(options.PredictionRuns,'table')} = table()
        options.Model {mustBeTextScalar,mustBeMember(options.Model, ...
            ["linear","interactions","quadratic","purequadratic"])} = "linear"
        options.Terms = []
        options.PotentialTerms {mustBePotentialTerms(options.PotentialTerms)} = []
        options.PriorSD (1,1) {mustBeNumeric,mustBeReal, ...
            mustBeGreaterThanOrEqual(options.PriorSD,0.01),mustBeLessThanOrEqual(options.PriorSD,10)} = 1
        options.Generators {mustBeTextScalar} = ""
        options.CompositeType {mustBeTextScalar,mustBeMember(options.CompositeType,["faced","inscribed"])} = "faced"
        options.MixturePoints {mustBeTextScalar,mustBeMember(options.MixturePoints, ...
            ["auto","lattice","simplex-centroid","vertices"])} = "auto"
        options.MixtureDegree {mustBeWholeOrEmpty(options.MixtureDegree,1)} = []
        options.FakeFactors {mustBeWholeOrEmpty(options.FakeFactors,0)} = []
        options.FoldOver (1,1) {mustBeA(options.FoldOver,'logical')} = false
        options.HypercubeCriterion {mustBeTextScalar,mustBeMember(options.HypercubeCriterion, ...
            ["random","maximin"])} = "random"
        options.NumStarts (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 10
        options.AvoidDuplicates {mustBeLogicalOrEmpty(options.AvoidDuplicates)} = []
        options.MaxCandidates (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBePositive} = 50000
        options.Randomize (1,1) {mustBeA(options.Randomize,'logical')} = true
        options.Blocks = []
        options.HardToChange = strings(1,0)
        options.NumWholePlots {mustBeWholeOrEmpty(options.NumWholePlots,2)} = []
        options.WholePlots = []
        options.WholePlotVarianceRatio (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonnegative} = 1
        options.BlockEffects {mustBeTextScalar,mustBeMember(options.BlockEffects, ...
            ["none","fixed","random"])} = "none"
        options.BlockVarianceRatio (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonnegative} = 1
        options.ProgressFcn = []
        options.Seed (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative,mustBeLessThanOrEqual(options.Seed,4294967295)} = 2300
    end
    family=string(options.Family);
    optimal=any(family==["d-optimal","i-optimal"]);
    budget=options.NumRuns;
    if ~isempty(budget) && (~isnumeric(budget) || ~isreal(budget) || ...
            ~isscalar(budget) || ~isfinite(budget) || budget<1 || budget~=fix(budget))
        error('patworks:doe:RunBudget','NumRuns must be a positive integer total budget.');
    end
    if ~isempty(options.ConstraintFcn) && ~isa(options.ConstraintFcn,'function_handle')
        error('patworks:doe:Constraint','ConstraintFcn must be a function handle or empty.');
    end
    if ~isempty(options.ProgressFcn) && ~isa(options.ProgressFcn,'function_handle')
        error('patworks:doe:ProgressFcn','ProgressFcn must be a function handle or empty.');
    end
    if ~optimal && ~isempty(options.Candidates)
        error('patworks:doe:Candidates','Candidates is supported only for d-optimal and i-optimal designs.');
    end
    [hard,structured]=patworks.doe.internal.checkDesignOptions(family,schema,options);
    if isempty(options.AvoidDuplicates), options.AvoidDuplicates=~structured; end
    points=string(options.MixturePoints);
    if points=="auto" && (family=="mixture" || ~isempty(options.MixtureDegree))
        points="lattice";                % an explicit degree asks for the lattice
    end
    degree=valueOr(options.MixtureDegree,3);
    limit=double(options.MaxCandidates); replicates=double(options.Replicates);
    stream=RandStream('mt19937ar','Seed',double(options.Seed));

    % What the user fixed: runs that are always in the plan, and the region it
    % should predict well in. The region is stored in the plan as the name-value
    % arguments of predictionRegion, so that diagnostics repeats it.
    forced=physicalRuns(schema,options.ForcedRuns);
    center=centerRuns(schema,double(options.CenterPoints));
    checkFixed(options.ConstraintFcn,[forced;center]);
    predictionRuns=physicalRuns(schema,options.PredictionRuns);
    checkPrediction(options.ConstraintFcn,predictionRuns,limit);
    definition=struct('ConstraintFcn',{options.ConstraintFcn}, ...
        'PredictionRuns',predictionRuns,'MixtureDegree',degree, ...
        'FallbackRuns',emptyRuns(schema));
    requested=[];                        % runs the family may give, before replicates
    if ~isempty(budget)
        requested=(double(budget)-height(forced)-height(center))/replicates;
    end

    % The runs of the family, and all runs in standard order.
    if optimal
        request=struct('Family',family,'Forced',forced,'Center',center, ...
            'NumSearched',requested,'Points',points,'Degree',degree, ...
            'Hard',hard,'Structured',structured,'Region',definition);
        found=patworks.doe.internal.optimalRuns(schema,options,request,stream);
        definition=found.RegionDefinition;
    else
        found=generatedRuns(schema,options,family,requested,points,degree,stream);
    end
    physical=[forced;repmat(found.Runs,replicates,1);center];
    n=height(physical);
    if ~isempty(budget) && n~=budget
        error('patworks:doe:RunBudget','Feasible design size differs from the explicit total budget.');
    end
    codes=schema.encode(physical);
    runTypes=[repmat("forced",height(forced),1); ...
        repmat("design",height(found.Runs)*replicates,1);repmat("center",height(center),1)];
    [replicateGroup,replicateIndex]=replicateNumbers(codes{:,:});

    % Blocks, whole plots and the order of execution.
    blocks=blockLabels(options.Blocks,n);
    layout=found.Layout;
    if structured && ~optimal
        layout=patworks.doe.internal.structuredLayout(schema,physical,(1:n).',n,hard,options);
    end
    [order,wholePlots]=patworks.doe.internal.executionOrder( ...
        codes,blocks,hard,layout,options.Randomize,stream);

    [~,modelInfo]=patworks.doe.modelMatrix(schema,physical, ...
        Model=options.Model,Terms=options.Terms);
    region=found.Region;
    if ~optimal
        settings=namedargs2cell(definition);
        region=patworks.doe.internal.predictionRegion(schema,modelInfo,settings{:});
    end
    if family=="definitive-screening"
        found.Details.Screening=addCorrelations(found.Details.Screening,codes{:,:}, ...
            schema.Types=="continuous");
    end
    provenance=provenanceRecord(options,found,hard,structured,height(forced),degree);
    if ~isempty(options.NumWholePlots) && ~isempty(forced)
        provenance.AssumedForcedWholePlots=wholePlots(1:height(forced));
    end
    plan=struct('Schema',schema,'PhysicalRuns',physical,'CodedRuns',codes, ...
        'RunIDs',"RUN-"+compose('%06d',(1:n).'),'RunOrder',order, ...
        'Blocks',{blocks},'RunTypes',runTypes,'ReplicateGroup',replicateGroup, ...
        'ReplicateIndex',replicateIndex,'Model',string(options.Model), ...
        'Terms',modelInfo.Terms,'ModelInfo',modelInfo,'Provenance',provenance, ...
        'Region',definition);
    plan.WholePlots=wholePlots;
    plan.ErrorStructure=statedErrors(structured,~isempty(wholePlots),options);
    if ~isempty(found.Potential), plan.PotentialTerms=found.Potential; end
    plan.Diagnostics=patworks.doe.internal.planDiagnostics(plan,region);
    if optimal && ~plan.Diagnostics.IsFullRank
        error('patworks:doe:RankDeficient','The selected design cannot estimate the stated model.');
    end
    if structured && plan.Diagnostics.IsFullRank, checkErrorDegrees(plan.Diagnostics); end
end

function found=generatedRuns(schema,options,family,requested,points,degree,stream)
    % Runs of the families without candidates, in the form of optimalRuns.
    if family=="latin-hypercube"
        engine="native";
        if options.HypercubeCriterion=="maximin", engine="native:maximin-latin-hypercube"; end
        [runs,details]=hypercubeRuns(schema,requested,options,stream);
    else
        engine="native:"+family;
        if any(family==["full-factorial","mixture"]), engine="native"; end
        if family=="central-composite", engine=engine+":"+string(options.CompositeType); end
        [runs,~,details,problem]=patworks.doe.internal.tableRuns(schema,family,options.Generators, ...
            NumRuns=requested,FoldOver=options.FoldOver, ...
            FakeFactors=valueOr(options.FakeFactors,2),CompositeType=options.CompositeType, ...
            MixturePoints=points,MixtureDegree=degree,MaxCandidates=options.MaxCandidates);
        if ~isempty(problem), throw(problem); end
    end
    mask=patworks.doe.internal.feasibleRuns(options.ConstraintFcn,runs);
    if ~any(mask)
        error('patworks:doe:NoFeasibleRuns','No feasible generated settings remain.');
    end
    found=struct('Runs',runs(mask,:),'Engine',engine,'Details',details, ...
        'CandidateCount',height(runs),'RejectedCount',sum(~mask),'CandidateIndices',[], ...
        'Region',[],'Layout',[],'Potential',[]);
end

function record=provenanceRecord(options,found,hard,structured,numForced,degree)
    % How the plan was made: the settings in force and what the family adds.
    record=struct('Family',string(options.Family),'Engine',found.Engine,'Seed',double(options.Seed), ...
        'Randomized',options.Randomize,'HardToChange',hard, ...
        'Replicates',double(options.Replicates),'CenterPoints',double(options.CenterPoints), ...
        'ForcedRunCount',numForced,'CandidateCount',found.CandidateCount, ...
        'RejectedCandidateCount',found.RejectedCount,'ConstraintApplied',~isempty(options.ConstraintFcn), ...
        'SelectedCandidateIndices',found.CandidateIndices, ...
        'GlobalOptimumCertified',false, ...
        'RandomizationScope',randomizationScope(structured,options.Randomize), ...
        'AssumedForcedWholePlots',[]);
    record.AlgorithmSettings=struct('Generators',string(options.Generators), ...
        'CompositeType',string(options.CompositeType), ...
        'MixturePoints',string(options.MixturePoints),'MixtureDegree',degree, ...
        'FakeFactors',valueOr(options.FakeFactors,2),'FoldOver',options.FoldOver, ...
        'HypercubeCriterion',string(options.HypercubeCriterion), ...
        'NumTries',double(options.NumStarts),'NumStarts',double(options.NumStarts), ...
        'AvoidDuplicates',options.AvoidDuplicates,'MaxCandidates',double(options.MaxCandidates));
    record.ConstraintFunction="";
    if ~isempty(options.ConstraintFcn)
        record.ConstraintFunction=string(func2str(options.ConstraintFcn));
    end
    for name=reshape(string(fieldnames(found.Details)),1,[])
        record.(name)=found.Details.(name);
    end
end

function [group,index]=replicateNumbers(codes)
    % Runs with one setting share a GROUP and are counted in INDEX.
    n=size(codes,1);
    [~,~,group]=unique(codes,'rows');
    index=zeros(n,1); seen=zeros(max(group),1);
    for row=1:n
        seen(group(row))=seen(group(row))+1;
        index(row)=seen(group(row));
    end
end

function [runs,details]=hypercubeRuns(schema,count,options,stream)
    % Settings drawn from STREAM, for continuous factors only.
    if any(schema.Types~="continuous")
        error('patworks:doe:UnsupportedFamily','This family supports continuous process factors only.');
    end
    if isempty(count)
        error('patworks:doe:RunBudget','Latin hypercube planning requires a total NumRuns.');
    end
    if count<1 || count~=fix(count)
        error('patworks:doe:RunBudget','The LHS budget must accommodate the fixed and replicated rows.');
    end
    if count>options.MaxCandidates
        error('patworks:doe:CandidateBudget','LHS count exceeds MaxCandidates.');
    end
    p=numel(schema.Names); details=struct();
    if options.HypercubeCriterion=="maximin"
        [values,found]=patworks.doe.internal.maximinLatinHypercube( ...
            count,p,stream,double(options.NumStarts));
        details.MinDistance=found.MinDistance;
    else
        values=zeros(count,p);
        for k=1:p
            values(:,k)=2*((randperm(stream,count).'-1+rand(stream,count,1))/count)-1;
        end
    end
    runs=schema.decode(array2table(values,VariableNames=cellstr(schema.Names)));
end

function runs=physicalRuns(schema,runs)
    if isempty(runs), runs=emptyRuns(schema); return; end
    runs=schema.decode(schema.encode(runs));
end

function runs=emptyRuns(schema)
    runs=schema.decode(array2table(zeros(0,numel(schema.Names)), ...
        VariableNames=cellstr(schema.Names)));
end

function runs=centerRuns(schema,count)
    if count==0, runs=emptyRuns(schema); return; end
    if any(schema.Types=="categorical")
        error('patworks:doe:CenterPoints','Categorical factors have no unique center; supply explicit ForcedRuns.');
    end
    values=zeros(1,numel(schema.Names));
    groups=reshape(unique(schema.MixtureGroups(schema.Types=="mixture"),'stable'),1,[]);
    for group=groups
        mask=schema.MixtureGroups==group;
        lower=schema.Bounds(mask,1).'; capacity=diff(schema.Bounds(mask,:),1,2).';
        values(mask)=lower+(1-sum(lower))*capacity/sum(capacity);
    end
    runs=schema.decode(array2table(repmat(values,count,1), ...
        VariableNames=cellstr(schema.Names)));
end

function blocks=blockLabels(blocks,n)
    if isempty(blocks), blocks=ones(n,1); end
    if ~(isnumeric(blocks) || islogical(blocks) || isstring(blocks) || iscellstr(blocks) || iscategorical(blocks)) || ...
            ~isvector(blocks) || numel(blocks)~=n || any(ismissing(blocks)) || ...
            isnumeric(blocks) && (~isreal(blocks) || any(~isfinite(blocks)))
        error('patworks:doe:Blocks','Blocks requires one finite/nonmissing label per standard-order run.');
    end
    blocks=reshape(blocks,[],1);
end

function screening=addCorrelations(screening,codes,continuous)
    % Largest correlations between factors and between squares of a plan.
    screening.MaxMainEffectCorrelation=largestCorrelation(codes);
    screening.MaxQuadraticCorrelation=largestCorrelation(codes(:,continuous).^2);
end

function largest=largestCorrelation(columns)
    % NaN with fewer than two columns or runs, or when a column is constant.
    largest=NaN;
    if min(size(columns))<2, return; end
    correlation=corrcoef(columns);
    values=abs(correlation(~eye(size(correlation,1))));
    if any(isnan(values)), return; end
    largest=max(values);
    if largest<1e-12, largest=0; end               % rounding
end

function errors=statedErrors(structured,hasPlots,options)
    % The assumptions of the criterion and of Diagnostics.
    errors=struct('Structured',structured,'WholePlotVarianceRatio',0, ...
        'BlockEffects',string(options.BlockEffects),'BlockVarianceRatio',0);
    if structured && hasPlots
        errors.WholePlotVarianceRatio=double(options.WholePlotVarianceRatio);
    end
    if errors.BlockEffects=="random"
        errors.BlockVarianceRatio=double(options.BlockVarianceRatio);
    end
end

function checkFixed(callback,runs)
    if any(~patworks.doe.internal.feasibleRuns(callback,runs))
        error('patworks:doe:InfeasibleForcedRun','A forced or center setting violates ConstraintFcn.');
    end
end

function checkPrediction(callback,runs,limit)
    if height(runs)>limit
        error('patworks:doe:PredictionRuns', ...
            'PredictionRuns has %d rows, more than MaxCandidates (%d).',height(runs),limit);
    end
    if any(~patworks.doe.internal.feasibleRuns(callback,runs))
        error('patworks:doe:PredictionRuns','A prediction run violates ConstraintFcn.');
    end
end

function checkErrorDegrees(info)
    % A variance without degrees of freedom makes the later analysis fail.
    if info.ErrorStructure.BlockEffects~="random" && isnan(info.WholePlotDegreesOfFreedom)
        return                           % fixed blocks: fitted without a variance between them
    end
    freedom=[info.BlockDegreesOfFreedom,info.WholePlotDegreesOfFreedom,info.RunDegreesOfFreedom];
    missing=freedom<1;                   % NaN: the plan has no such part
    if ~any(missing), return; end
    parts=["between blocks","between whole plots","between runs"];
    remedies=["blocks that repeat settings","whole plots that repeat settings","runs"];
    warning('patworks:doe:ErrorDegreesOfFreedom', ...
        ['The plan leaves no degrees of freedom %s, so that variance cannot be estimated and ' ...
        'fitResponseSurface will refuse the analysis. Add %s, or use a smaller model.'], ...
        strjoin(parts(missing)," or "),strjoin(remedies(missing)," and "));
end

function text=randomizationScope(structured,randomize)
    if ~structured
        text="Within fixed blocks; whole-plot settings contiguous; block effects not automatically fitted";
    elseif randomize
        text="Whole plots randomized within blocks, runs randomized within whole plots; " + ...
            "assumed variances in ErrorStructure";
    else
        text="Not randomized; runs ordered by block, whole plot and standard order; " + ...
            "assumed variances in ErrorStructure";
    end
end

function mustBeWholeOrEmpty(value,lowest)
    %mustBeWholeOrEmpty - [] or one integer of at least LOWEST
    if isempty(value), return; end
    mustBeNumeric(value); mustBeReal(value); mustBeScalarOrEmpty(value);
    mustBeFinite(value); mustBeInteger(value); mustBeGreaterThanOrEqual(value,lowest);
end

function mustBeLogicalOrEmpty(value)
    if isempty(value), return; end
    mustBeA(value,'logical'); mustBeScalarOrEmpty(value);
end

function mustBePotentialTerms(value)
    %mustBePotentialTerms - [], a model name or an exponent matrix
    if isempty(value), return; end
    if ischar(value) || isstring(value)
        mustBeTextScalar(value); mustBeMember(value,["interactions","quadratic","purequadratic"]);
        return
    end
    mustBeNumeric(value); mustBeReal(value); mustBeFinite(value);
    mustBeInteger(value); mustBeNonnegative(value);
end

function value=valueOr(value,default)
    if isempty(value), value=default; end
    value=double(value);
end
