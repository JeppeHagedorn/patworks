# Planning and analysing experiments

`patworks.doe` helps you choose the runs of an experiment, writes the run
sheet, and tells you afterwards which factors matter, whether the model fits
and where to run the process. It covers screening, response surfaces,
mixtures, plans with few runs, factors that are hard to change and runs in
blocks. If you cannot plan all runs at once, it proposes the next ones from the
results so far. Everything runs in base MATLAB; no design family needs another
toolbox. The rule that matters most: **state the factors, their limits, the
number of runs and the model before the first run, and analyse the runs the way
they were actually made.**

## Which one do I use?

Start with your situation, not with the name of a design.

| Your situation | Design | Call (after `patworks.doe.design(factors, `) |
| --- | --- | --- |
| Two or three factors, all combinations are affordable | [Full factorial](#a-few-factors-all-combinations) | `Family="full-factorial"` |
| Many factors: which ones matter? They can be set to three levels | [Definitive screening](#screening-which-factors-matter) | `Family="definitive-screening", Model="purequadratic"` |
| The same, with two levels and as few runs as possible | [Plackett–Burman](#screening-which-factors-matter) | `Family="plackett-burman"` |
| The same, and you want to decide which effects are mixed up | [Fractional factorial](#screening-which-factors-matter) | `Family="fractional-factorial", Generators="a b c abc"` |
| A few important factors: find the best setting | [Response surface](#response-surface-where-is-the-best-setting) | `Family="central-composite"` or `"box-behnken"`, with `CenterPoints=3, Model="quadratic"` |
| A formulation: the parts sum to one | [Mixture](#mixtures-and-formulations) | `Family="mixture", MixturePoints="vertices"` |
| Some settings are impossible, categories with three or more labels, or the number of runs is given | [Optimal design](#a-given-number-of-runs-or-an-irregular-region) | `Family="i-optimal", NumRuns=N` to predict, `"d-optimal"` to estimate effects |
| Few runs, and interactions are possible but not certain | [Potential terms](#interactions-that-are-only-possible) | `Family="d-optimal", NumRuns=N, PotentialTerms="interactions"` |
| A factor is slow or costly to change (temperature, column, coating) | [Split-plot](#a-factor-that-is-hard-to-change) | `Family="i-optimal", NumRuns=N, HardToChange="Temperature", NumWholePlots=7` |
| The runs take several days or several lots of material | [Blocks](#runs-in-blocks) | add `Blocks=labels, BlockEffects="fixed"` |
| Extend an experiment that is already done, for a model with more terms | [Extension](#extend-an-experiment) | `Family="i-optimal", NumRuns=N, ForcedRuns=oldRuns`, old and new runs in two blocks |
| Runs come one after another or in small rounds, and only the best setting matters | [Which run next?](#which-run-next) | no design: `patworks.doe.suggestRuns(factors, [], Goals="maximize")` |
| No model yet: spread runs evenly, for example for calibration samples or a simulation | [Latin hypercube](#spread-the-runs-evenly) | `Family="latin-hypercube", NumRuns=N` |

To choose among samples that you already have, use
`patworks.modelSelection.selectSamples` instead (Kennard–Stone, DUPLEX).

What each function answers:

| Question | Call |
| --- | --- |
| Which design suits my question, and how many runs? | `patworks.doe.suggestDesign(factors, Goal="predict")` |
| In which order do I make the runs? | `patworks.doe.planRunSheet(plan)`, `patworks.doe.exportPlan(plan, file)` |
| Can the plan estimate the model, and how precisely? | `plan.Diagnostics`, `patworks.doe.diagnostics(plan)` |
| How precise will predictions be? | `patworks.doe.predictionError(plan, ResidualSD=s)` |
| Would it detect an effect that matters to me? | `patworks.doe.designPower(plan, ResidualSD=s, EffectSize=e)` |
| Which effects can I not tell apart? | `patworks.doe.aliasMatrix(plan)` |
| Which terms matter, and does the model fit? | `patworks.doe.fitResponseSurface(...)`, then `model.analyze()` |
| What do I expect at a new setting? | `model.predict(runs, Interval="prediction")` |
| How do I get the results back into the order of the plan? | `patworks.doe.joinResults(plan, file)` |
| Which setting serves several goals and limits? | `patworks.doe.findBestSetting(model, Goals=G, Limits=L)` |
| Where are all limits met? | `patworks.doe.goalRegion(model, Limits=L)` |
| Which row of my own list of settings is best? | `patworks.doe.optimizeCandidates`, `patworks.doe.desirability` |
| Where are all specifications met with 90 % probability? | `patworks.doe.designSpaceMC` |
| Do new runs agree with the model? | `patworks.doe.confirmRuns(model, setting, y)` |
| [Which run next](#which-run-next), from the results so far, and when to stop? | `patworks.doe.suggestRuns(plan, results, Goals=G)` |
| How do I add a round of runs to a plan that is under way? | `patworks.doe.addRuns(plan, newRuns)` |
| What if the response has a ridge, a plateau or two peaks? | `patworks.doe.GaussianProcessModel(factors, runs, y)` |
| Which spectrum belongs to which run? | `patworks.doe.joinSpectra` |
| Which wavelengths respond to a factor? | `patworks.doe.asca` |

Two windows do the same without code: [Experiment](APPS.md#experiment) plans the
runs and shows what a plan can detect, and [Response
surface](APPS.md#response-surface) finds and checks the best setting. Its page [Next
runs](APPS.md#next-runs) also suggests which runs to make next and says when it is
reasonable to stop. Both windows write the script of what you did.

A usual path is to screen many factors, to fit a response surface in the two to
four that matter, and to confirm the chosen setting with new runs. If the runs come
in small rounds anyway, or if a second-order model may not fit, go in rounds instead:
[Which run next?](#which-run-next)

### Let PATworks suggest the design

Not sure which plan to use? Declare the factors and say what you want to learn:
`"screen"` (which factors matter), `"predict"` or `"optimize"`.

```matlab
process = patworks.doe.FactorSchema(["Temperature","pH","Time"], Bounds=[40 80; 5 8; 10 60]);
[suggestion, families] = patworks.doe.suggestDesign(process, Goal="predict");
suggestion.Reason
suggested = namedargs2cell(suggestion.Options);
newPlan = patworks.doe.design(process, suggested{:}, Seed=1);
precision = patworks.doe.predictionError(newPlan, ResidualSD=0.4);
[precision.AverageError, precision.LargestError]
```

For three factors this is an I-optimal plan of 17 runs, three of them center
runs. `suggestion.Reason` says why, `suggestion.LeastRuns` how far the number of
runs can go down, and `families` what every other design would need or why it
does not suit. With six or more factors `Goal="optimize"` suggests a screening
plan first, unless the `NumRuns` you give is enough for a quadratic model (30 runs
for six factors). Give `NumRuns`, `Model`, `NumBlocks`, `HardToChange` or
`ConstraintFcn` to state what is already fixed.

To see such a plan and compare it with one of more or fewer runs, open
`patworks.app.Experiment(process)` ([guide](APPS.md#experiment)).

## Worked example

Three factors, a yield, and the question where the yield is highest. The
response is invented: it depends on Temperature and pH but not on Time, so you
can compare the analysis with the truth.

```matlab
factors = patworks.doe.FactorSchema(["Temperature","pH","Time"], ...
    Bounds=[20 80; 4 8; 10 30], Units=["degC","","min"]);
plan = patworks.doe.design(factors, Family="central-composite", ...
    CenterPoints=4, Model="quadratic", Seed=42);
sheet = patworks.doe.planRunSheet(plan);
head(sheet)
```

The plan has 18 runs: the 8 corners, 6 points on the faces and the center four
times. `sheet` lists them in the random order in which to make them, each with
its `RunID`. Add the results to the sheet, then put them back in the order of
the plan:

```matlab
% Instead of a laboratory: an invented process with small run-to-run errors.
x = plan.CodedRuns;                      % every factor from -1 to +1
noise = [.4 -.9 .7 -.2 -.6 1.1 .3 -.8 .5 -.4 .9 -.7 .2 -.3 -.5 .8 -.1 .6].';
truth = 70 + 6*x.Temperature - 3*x.pH + 2*x.Temperature.*x.pH - 4*x.Temperature.^2;
measured = truth + noise;
sheet.Yield = measured(sheet.StandardOrder);        % you: type the results here

yield = zeros(height(sheet), 1);
yield(sheet.StandardOrder) = sheet.Yield;           % back to the order of the plan
model = patworks.doe.fitResponseSurface(plan.Schema, plan.PhysicalRuns, yield, ...
    Model="quadratic");
result = model.analyze(ResponseNames="Yield");
result.Anova(:, ["Source","DF","SumSq","F","pValue"])
result.Statistics
```

| Source | DF | SumSq | F | pValue |
| --- | --- | --- | --- | --- |
| Model | 9 | 550.6 | 130 | 1e-7 |
| Temperature | 1 | 349.3 | 742 | 4e-9 |
| pH | 1 | 99.9 | 212 | 5e-7 |
| Time | 1 | 0.44 | 0.94 | 0.36 |
| Temperature:pH | 1 | 24.5 | 52 | 9e-5 |
| Temperature:Time | 1 | 0.98 | 2.1 | 0.19 |
| pH:Time | 1 | 0.72 | 1.5 | 0.25 |
| Temperature^2 | 1 | 44.1 | 94 | 1e-5 |
| pH^2 | 1 | 0.0006 | 0.001 | 0.97 |
| Time^2 | 1 | 0.05 | 0.11 | 0.75 |
| Residual | 8 | 3.77 | | |
| Lack of fit | 5 | 2.67 | 1.5 | 0.40 |
| Pure error | 3 | 1.10 | | |
| Total | 17 | 554.4 | | |

Read it from the bottom. The *lack of fit* is not larger than the scatter of the
repeated center runs explains (p = 0.40), so nothing says that the model is
wrong. Then the terms: Temperature, pH, their interaction and the curvature in
Temperature are active, and no term with Time is. In `Statistics`, the residual
standard deviation is 0.69, R² is 0.99 and the *predicted* R², which leaves out
each run in turn, is 0.92.

The model can now predict. With Time at 20 min, look for the best setting on a
grid and draw the surface:

```matlab
[T, P] = ndgrid(20:5:80, 4:0.5:8);
settings = table(T(:), P(:), repmat(20, numel(T), 1), VariableNames=["Temperature","pH","Time"]);
best = patworks.doe.optimizeCandidates(model, settings, Goals="maximize", Bounds=[50 80]);
best.PhysicalRuns
[expected, lower, upper] = model.predict(best.PhysicalRuns, Interval="prediction")
patworks.plot.designSpace(plan, model, Fixed=struct("Time",20), ...
    ResponseName="Yield", ResponseUnits="%");
```

The proposal is 65 °C and pH 4 with a yield of 74.4. A new run there should fall
between 72.5 and 76.3 with 95 % confidence. That is a prediction, not a result:
make the run a few times and see whether it does. A best setting at the edge of
the region, here pH 4, also says that a wider pH range may be worth a second
experiment.

The [experimental design lesson](../examples/learn/experimentalDesignPlanning.m)
and `demoExperimentalDesign` go through the same steps with more pictures;
`demoExperimentWindows` does them in the two windows.

## Words used in this guide

| Word | Meaning |
| --- | --- |
| Factor, setting | What you change (Temperature), and the value it has in a run (50 °C) |
| Coded scale | Every continuous factor runs from −1 (lower bound) to +1 (upper bound), so that effects can be compared. Coefficients are on this scale: a coefficient of 6 means +12 from bound to bound |
| Term | One piece of the model: a factor (*main effect*), a product (*interaction*: the effect of one factor depends on another) or a square (*curvature*) |
| Replicate | A complete new run at the same setting. Measuring one sample twice is not a replicate |
| Center point | A run in the middle of all ranges. Repeated center points show the run-to-run scatter and reveal curvature |
| Pure error | The scatter between replicates. No model can remove it |
| Lack of fit | What the model misses beyond the pure error |
| Alias | Two effects that the runs cannot tell apart |
| Block | A group of runs made under the same conditions, such as a day or a lot |
| Whole plot | A group of runs made after a hard-to-change factor was set once |
| Round | The runs that are made before anybody looks at the results again |
| Recommended setting (*Best*) | The setting the model favours now. Not the run with the highest result, which may have been lucky |
| Worthwhile gain | The smallest improvement that is worth more runs to you |
| Power | The chance that the analysis finds an effect of a given size |

## Declare the factors

```matlab
process = patworks.doe.FactorSchema(["Dose","Catalyst"], ...
    Types=["continuous","categorical"], Bounds=[1 3; NaN NaN], ...
    Levels={[1 2 3], ["A","B","C"]}, Units=["g/L",""]);
runs = table([1;2;3], ["A";"C";"B"], VariableNames=["Dose","Catalyst"]);
coded = process.encode(runs)             % Dose -1, 0, 1; Catalyst 1, 3, 2
restored = process.decode(coded);
```

- `Types` are `"continuous"`, `"categorical"` or `"mixture"`.
- `Bounds` are hard limits. No plan leaves them, and a setting outside them is
  an error, also when you predict. Choose them as wide as is safe: effects are
  easier to see over a wide range.
- Numeric `Levels` are the settings that full factorial, mixture and optimal plans
  choose from. Without them a full factorial or mixture plan uses the two bounds,
  and an optimal plan the bounds and the middle. Other values inside the bounds
  stay valid.
- Categorical `Levels` are unique text labels. Models treat them as labels,
  never as numbers; the first label is the reference of the coefficients.
- Units are labels; nothing is converted.
- The parts of a mixture sum to one, as fractions. Several mixtures in one
  experiment get names in `MixtureGroups`.

Missing factors, unknown labels, values outside the bounds and mixtures that do
not sum to one are errors. Nothing is clipped or rescaled in silence.

## What all plans share

A plan is a struct. `PhysicalRuns` and `CodedRuns` hold one row per run in
*standard order*, the order in which the design was generated. `RunIDs` name
these rows and `RunOrder` says in which order to make them. `planRunSheet` lists
the runs in that order.

- **Randomization** is on by default. It keeps slow drifts, such as an ageing
  sensor, from looking like the effect of a factor. `Seed` makes the order
  repeatable; the global random stream is not touched.
- **`NumRuns`** is always the total number of experiments, with forced runs,
  replicates and center points. A family with a fixed size refuses another
  number.
- **`Replicates=K`** repeats the generated runs K times. **`CenterPoints`** adds
  runs in the middle. A category has no middle: give such settings as
  `ForcedRuns`, a table of runs that must be in the plan. Neither forced nor
  center runs are multiplied by `Replicates`.
- **`ConstraintFcn`** takes a table of runs and returns `true` for those that can
  be made. It removes generated runs, which can spoil a factorial: read
  `plan.Provenance.RejectedCandidateCount` and the diagnostics. For a real
  constraint an [optimal design](#a-given-number-of-runs-or-an-irregular-region)
  is the better choice. A forced or center run that breaks the constraint is an
  error.
- **`Model`** is the model you intend to fit: `"linear"`, `"interactions"`
  (adds the products), `"purequadratic"` (linear terms and squares) or
  `"quadratic"` (products and squares). The diagnostics judge the plan by it.

How many runs do you need? At least one for every term of the model, some for the
error, and enough for the [power](#would-the-plan-detect-the-effect) you want.
A number below is the size of the design without replicates or added center
points (definitive screening with a two-label category has one run more):

| Factors | 3 | 4 | 5 | 6 | 7 | 8 |
| --- | --- | --- | --- | --- | --- | --- |
| Terms of the quadratic model | 10 | 15 | 21 | 28 | 36 | 45 |
| `plackett-burman` | 8 | 8 | 8 | 8 | 8 | 12 |
| `definitive-screening` | 13 | 13 | 17 | 17 | 21 | 21 |
| `full-factorial`, two levels | 8 | 16 | 32 | 64 | 128 | 256 |
| `central-composite` | 14 | 24 | 42 | 76 | 142 | 272 |
| `box-behnken` | 12 | 24 | 40 | 48 | 56 | 112 |

`d-optimal`, `i-optimal` and `latin-hypercube` have the size you ask for.

## A few factors, all combinations

```matlab
full = patworks.doe.design(process, Family="full-factorial", ...
    Replicates=2, Model="interactions", Seed=1);
height(full.PhysicalRuns)                % 3 doses x 3 catalysts x 2 = 18
full.Diagnostics.ResidualDegreesOfFreedom
```

Every combination is made, so all main effects and interactions are clear of
each other. It works for any mix of continuous and categorical factors. The
replicates give the pure error; without them there is no test of lack of fit.
Mixtures need another family.

## Screening: which factors matter?

A screening plan spends few runs on many factors. The price is that some effects
are mixed up with others. The three families differ in which.

| Family | Levels and size | What is mixed up |
| --- | --- | --- |
| `definitive-screening` | Three levels, about twice as many runs as factors, 3 to 50 factors | Main effects are clear of all squares and two-factor interactions. Squares and interactions are partly mixed with each other |
| `plackett-burman` | Two levels, 8, 12, ..., 48 runs, up to 47 factors | Main effects are partly mixed with two-factor interactions. Some can be fully mixed in plans of 8 or 16 runs, and in 40 runs with 39 factors; `Provenance.Screening.AliasStatement` says so. `FoldOver=true` doubles the runs and clears them |
| `fractional-factorial` | Two levels, a power of two runs | You choose it with `Generators`; read `Provenance.Confounding` |

All three take continuous factors and categories with two labels. Choose
definitive screening when the factors can be set to a middle value: it also shows
curvature, and it is the safest when interactions are likely. (With categories,
its main effects are no longer exactly independent of each other.)

### Definitive screening, and how to analyse it

```matlab
six = patworks.doe.FactorSchema(["Temperature","pH","Time","Flow","Stirring","Loading"], ...
    Bounds=[20 80; 4 8; 10 60; 1 5; 100 500; 2 10], ...
    Units=["degC","","min","mL/min","rpm","g/L"]);
screen = patworks.doe.design(six, Family="definitive-screening", ...
    Model="purequadratic", Seed=1);
height(screen.PhysicalRuns)                        % 17
screen.Diagnostics.ResidualDegreesOfFreedom        % 4, from two spare columns

x = screen.CodedRuns;                              % an invented response again
noise = [.3 -.5 .6 -.1 -.7 .4 .2 -.4 .8 -.3 -.2 .5 -.6 .1 .7 -.8 .2].';
y = 60 + 5*x.Temperature - 3*x.Time - 6*x.Temperature.^2 + 3*x.Temperature.*x.Time + noise;
first = patworks.doe.fitResponseSurface(six, screen.PhysicalRuns, y, Model="purequadratic");
screened = first.analyze();
screened.Anova(:, ["Source","DF","F","pValue"])
```

Trust the main effects: Temperature (p = 0.004) and Time (p = 0.02) stand out,
the other four do not. Do not trust the squares yet. This model has no
interactions, and the interaction of Temperature and Time that is in the data
leaks into them: the coefficients of the squares of pH, Flow, Stirring and
Loading come out near ±3 although their true value is 0, and the residual
standard deviation is 3.2 instead of about 0.6. So keep the active factors and
fit them again with the full quadratic model. The 17 runs support that for any
three factors:

```matlab
active = patworks.doe.FactorSchema(["Temperature","Time"], ...
    Bounds=[20 80; 10 60], Units=["degC","min"]);
final = patworks.doe.fitResponseSurface(active, ...
    screen.PhysicalRuns(:, ["Temperature","Time"]), y, Model="quadratic");
refit = final.analyze();
refit.Anova(:, ["Source","DF","F","pValue"])
refit.Statistics
```

Now the interaction is found, the residual standard deviation is 0.60 and the
lack of fit is not significant (p = 0.27). If the second fit still showed a clear
lack of fit, a factor or a term would be missing.

`FakeFactors` (default 2) are the spare columns: they buy the degrees of freedom
for the error. With 0 the plan is smaller, but a `"purequadratic"` model can then
use up all runs and leave nothing to test against.

### Plackett–Burman

```matlab
eight = patworks.doe.FactorSchema("X" + (1:8));
few = patworks.doe.design(eight, Family="plackett-burman", Seed=1);
height(few.PhysicalRuns)                           % 12
few.Provenance.Screening.AliasStatement
folded = patworks.doe.design(eight, Family="plackett-burman", FoldOver=true, Seed=1);
folded.Provenance.Screening.AliasStatement         % 24 runs, main effects are clear
```

In the 12 runs, a two-factor interaction shifts the main effects of the other
factors by up to a third of its own size. That is fine while main effects
dominate. `NumRuns` asks for a larger design, `Provenance.Screening.SpareColumns`
says how many degrees of freedom are left for the error.

### Fractional factorial

```matlab
four = patworks.doe.FactorSchema(["Temperature","pH","Flow","Time"], ...
    Bounds=[20 80; 4 8; 1 5; 10 30], Units=["degC","","mL/min","min"]);
fraction = patworks.doe.design(four, Family="fractional-factorial", ...
    Generators="a b c abc", Seed=1);
fraction.Provenance.Resolution                     % 4
fraction.Provenance.Confounding                    % e.g. Temperature:pH + Flow:Time
```

`Generators` has one word per factor. A single letter is a base factor with all
combinations (use the letters from `a` without a gap, and capital letters only
after `z`); a longer word is the
product of its letters, and a leading `-` changes its sign. Other letters stop with
`patworks:doe:Generators`, whereas `fracfact` of the Statistics and Machine Learning
Toolbox reads `"a c ac"` and `"A B AB"` as `"a b ab"`. Here Time is set to
the product of the other three, and 8 runs replace 16. The *resolution* says how
bad the mixing is:

- 3: main effects are mixed with two-factor interactions.
- 4: main effects are clear, but two-factor interactions are mixed with each other.
- 5 or more: main effects and two-factor interactions are all clear of each other.

`Confounding`, `DefiningRelation` and `Resolution` describe the generated
fraction, before a constraint removes runs or forced runs are added;
`aliasMatrix` describes the final plan.

## Response surface: where is the best setting?

To find an optimum you need curvature, so at least three levels per factor and a
quadratic model.

| Family | Where the runs are | Choose it when |
| --- | --- | --- |
| `central-composite` | Corners, faces and center. `CompositeType="faced"` (default): three levels, all inside the bounds | Default for 2 to 5 factors |
| `central-composite`, `CompositeType="inscribed"` | The same pattern shrunk so that its axial points lie on the bounds: five levels, *rotatable* (equal precision in every direction) | You care about a round region in the middle, not about the corners |
| `box-behnken` | Middle of the edges and center, no corners, three levels, 3 or more factors | All factors at their extremes together would be unsafe or useless |
| `i-optimal` | Where they lower the prediction error most | The number of runs or the region does not fit the others |

```matlab
boxBehnken = patworks.doe.design(factors, Family="box-behnken", CenterPoints=3, ...
    Model="quadratic", Seed=1);
inscribed = patworks.doe.design(factors, Family="central-composite", ...
    CompositeType="inscribed", CenterPoints=4, Model="quadratic", Seed=1);
plan.Diagnostics.AveragePredictionVariance         % face centered, 18 runs: 0.31
boxBehnken.Diagnostics.AveragePredictionVariance   % 15 runs: 0.38
inscribed.Diagnostics.AveragePredictionVariance    % 18 runs: 0.78
```

The average prediction variance is the squared error of the predicted mean,
averaged over the whole range of the factors and divided by the variance of a
single run; lower is better. The inscribed design is poor by this measure because
the box includes the corners, where it has no runs.

Always add center points. A Box–Behnken plan, and an inscribed composite with 2
or 4 factors, cannot fit the quadratic model without one. Box–Behnken designs
follow the published table for 3 to 7, 9 to 12 and 16 factors; other sizes use
all pairs of factors and are large.

The bounds are hard limits, so there is no circumscribed design with points
outside them. If your bounds describe the corners and the process can go further,
declare the wider limits and use `"inscribed"`: the runs are the same.

## Mixtures and formulations

In a mixture the parts sum to one, so no part can change alone. Declare the
parts as `"mixture"` with the range each may have:

```matlab
tablet = patworks.doe.FactorSchema(["Filler","Binder","Disintegrant"], ...
    Types=["mixture","mixture","mixture"], ...
    Bounds=[.60 .90; .05 .25; .02 .15]);
blend = patworks.doe.design(tablet, Family="mixture", MixturePoints="vertices", ...
    Replicates=2, Model="quadratic", Seed=1);
height(blend.PhysicalRuns)                         % 11 blends, each made twice

b = blend.PhysicalRuns;                            % an invented tablet strength
noise = [.3 -.75 .6 .15 -.45 .9 -.3 .45 -.9 .75 -.15 -.6 .45 .15 -.3 .9 -.75 .3 .6 -.45 -.15 .3].';
strength = 60*b.Filler + 140*b.Binder + 20*b.Disintegrant + noise;
linearBlend = patworks.doe.fitResponseSurface(tablet, b, strength, Model="linear");
blending = linearBlend.analyze(ResponseNames="Strength");
blending.Blending(:, ["Term","Estimate","Lower","Upper"])
blending.Anova(:, ["Source","DF","F","pValue"])
```

`MixturePoints` chooses the blends:

- `"vertices"`: the corners of the allowed region, the middle of its edges and
  two-dimensional faces, and its center. The choice for parts with bounds, up to
  14 parts. Here: 5 corners, 5 edges and the center.
- `"simplex-centroid"`: all equal blends of one, two, ... parts, when no upper
  bound cuts the region.
- `"lattice"`, the default of this family: fractions that are multiples of
  `1/MixtureDegree` (default 3) inside the bounds. With narrow bounds there may be
  none, as in this example; the error then points to `"vertices"`.

Process factors in the same schema are crossed with the blends. That grows fast;
select a part of them with `Family="i-optimal"` and `NumRuns`.

**Read `Blending` and the mixture rows of `Anova`, not the coefficient table.**
With an intercept one part has to be left out of the coefficients
(`DroppedMixtureFactors`), so they compare with that part. `Blending` has one
row per part: the predicted response of that part alone. Here the estimates are
60, 140 and 21. They are extrapolations, since no blend is pure binder; they say in
which direction a part pulls. The row `mixture` of `Anova` tests whether the
composition matters at all, and `mixture^2`, with `Model="quadratic"`, whether
blending is more than a weighted average.

Use `Model="linear"` or `"quadratic"` for mixtures. `"interactions"` has products
without the squares, and that model depends on which part is left out.

## A given number of runs, or an irregular region

The optimal families choose `NumRuns` runs from a list of candidates for the
model you state. `"i-optimal"` makes the predictions precise, averaged over the
region; `"d-optimal"` makes the coefficients precise. For finding a good setting
take I, for finding out which effects are real take D.

```matlab
two = patworks.doe.FactorSchema(["Temperature","pH"], Bounds=[20 80; 4 8], Units=["degC",""]);
dPlan = patworks.doe.design(two, Family="d-optimal", Model="quadratic", NumRuns=12, ...
    AvoidDuplicates=false, NumStarts=30, Seed=1);
iPlan = patworks.doe.design(two, Family="i-optimal", Model="quadratic", NumRuns=12, ...
    AvoidDuplicates=false, NumStarts=30, Seed=1);
[dPlan.Diagnostics.AveragePredictionVariance, iPlan.Diagnostics.AveragePredictionVariance]
[dPlan.Diagnostics.DEfficiency, iPlan.Diagnostics.DEfficiency]
```

For this case all plans of 12 runs on the 3 x 3 grid were compared: the best
D-optimal plan has an average prediction variance of 0.399, the best I-optimal
plan 0.303. The latter runs the center four times and has 88 % of the
D-efficiency of the former.

`AvoidDuplicates` is `true` by default, so each setting is chosen at most once.
Set it to `false`, or add `CenterPoints`, when you want repeats for the pure error
and the test of lack of fit. It is also needed when there are fewer candidates
than runs: two factors at three levels give only nine.

### Settings that cannot be combined

A limit on a combination of factors is easiest to write as text:

```matlab
gentle = patworks.doe.linearConstraint(factors, "Temperature + 10*pH <= 140");
gentlePlan = patworks.doe.design(factors, Family="i-optimal", Model="quadratic", ...
    NumRuns=14, ConstraintFcn=gentle, Seed=1);
```

For anything that is not a weighted sum, write a function of the table of runs:

```matlab
solvent = patworks.doe.FactorSchema( ...
    ["Temperature","pH","Water","Ethanol","Acetone"], ...
    Types=["continuous","continuous","mixture","mixture","mixture"], ...
    Bounds=[20 80; 4 8; .2 .8; 0 .8; 0 .8], ...
    Units=["degC","","fraction","fraction","fraction"]);
allowed = @(r) ~(r.Temperature > 70 & r.Acetone > 0.5);
constrained = patworks.doe.design(solvent, Family="d-optimal", NumRuns=16, ...
    MixtureDegree=5, Model="linear", NumStarts=20, Seed=744, ConstraintFcn=allowed);
constrained.Provenance.RejectedCandidateCount
constrained.Provenance.Search.StartEfficiency
```

The candidates are the declared `Levels` of each continuous factor (without
`Levels`: the two bounds and the middle), all labels of a category and, for a
mixture, the lattice (when all parts are free or `MixtureDegree` is given) or the
vertices and centroids of the bounded region. Squares need at least three
levels, so `Model="quadratic"` with a factor declared as `Levels=[20 80]` stops
with `patworks:doe:RankDeficient`. The constraint removes candidates; it does not
add any on its own boundary. Give your own table
in `Candidates` when the process can only be set to certain values or when you
want points on that boundary.

The search starts `NumStarts` times from random plans and exchanges runs until
nothing improves. It is not a proof that no better plan exists.
`Provenance.Search.StartEfficiency` shows how close the starts came to the best
one: if few are near 1, raise `NumStarts`. The same `Seed` gives the same plan
within one version of PATworks. Another version may choose other runs, so keep
the exported plan of a running campaign and do not generate it again.

### The region the plan should predict in

By default this is everything inside the bounds that `ConstraintFcn` allows, with
every setting equally important. If only part of it matters, list settings in
`PredictionRuns`, a table of physical settings: `"i-optimal"` then averages over
them, and the diagnostics of every family report the variance there.

```matlab
[T, P] = ndgrid(50:5:80, 4:0.5:6);
interest = table(T(:), P(:), VariableNames=["Temperature","pH"]);
focused = patworks.doe.design(two, Family="i-optimal", Model="quadratic", NumRuns=12, ...
    AvoidDuplicates=false, PredictionRuns=interest, Seed=1);
focused.Diagnostics.PredictionRegion
```

List enough different settings: a warning (`patworks:doe:PredictionRegion`) says
when they span fewer terms than the model, because the plan may then estimate the
others poorly. Without `PredictionRuns`, bounded mixtures and constraints are
described by a sample of the region, for which `ConstraintFcn` is called on
tables of up to 20000 rows. Listing `PredictionRuns` avoids that when the
function is slow.

### Interactions that are only possible

With few runs you may only afford the main effects, while some interactions could
exist. `PotentialTerms` keeps them out of the way of the terms you do estimate
(Bayesian D-optimal design, DuMouchel and Jones 1994):

```matlab
careful = patworks.doe.design(six, Family="d-optimal", NumRuns=12, ...
    PotentialTerms="interactions", Seed=1);
careful.Diagnostics.PotentialTerms
shifts = patworks.doe.aliasMatrix(careful, Omitted="potential");
```

A plain D-optimal plan of this size mixes main effects with interactions. This
one keeps them clear for about 8 % of the D-efficiency. It does **not** promise
that you can estimate an interaction. The table says for each one:

- `EstimableAlone`: you can add this term to the model if the others are zero.
- `EstimableTogether`: you can estimate it with all of them in the model.
- `LargestAlias` and `ShiftedTerm`: which model term it disturbs most if it
  exists and you leave it out, and by what share of its size.

Fit the stated model first. Add a potential term only if it is estimable, and
remember that a term that is estimable alone but not together can be another one
in disguise. Once a term is confirmed, add its row to `plan.Terms` and call
`patworks.doe.diagnostics(plan)` to see the diagnostics of the larger model.

`PriorSD` says how large such an effect may be over the range of its factors,
relative to the run-to-run standard deviation; 1 is a good default. For the
curvature of a mixture use `PotentialTerms="quadratic"`. The option works with
`"d-optimal"` only and not with whole plots or `BlockEffects`. For main effects
alone, a Plackett–Burman or definitive screening plan comes first.

## A factor that is hard to change

Suppose an oven or a reactor jacket takes hours to reach a new temperature. You
will not change it for every run. You set it, make a few runs with different pH
and flow, and set it again: a *split-plot* experiment, and every group of runs
after one setting is a *whole plot*. Name the factor and say how often you can
set it:

```matlab
reactor = patworks.doe.FactorSchema(["Temperature","pH","Flow"], ...
    Bounds=[20 80; 4 8; 1 5], Units=["degC","","mL/min"]);
splitPlan = patworks.doe.design(reactor, Family="i-optimal", Model="quadratic", NumRuns=28, ...
    HardToChange="Temperature", NumWholePlots=7, Seed=1);
splitPlan.Diagnostics.WholePlotDegreesOfFreedom        % 4
splitSheet = patworks.doe.planRunSheet(splitPlan);     % has a column WholePlot
head(splitSheet)
```

**Set the hard-to-change factor anew at the start of every whole plot, also when
its value stays the same.** Go to another value and back, or switch off and on.
Otherwise two whole plots are really one, and the analysis is wrong.

The reason is the error. Each setting of the temperature is a little off, and all
runs of the whole plot share that error. Temperature can therefore only be
judged against the scatter *between* whole plots, of which there are few, while
pH and Flow are judged against the smaller scatter between runs.
`WholePlotDegreesOfFreedom` counts what is left for the first: here seven settings
minus the three terms in Temperature alone (constant, linear, square). Aim for 3
or more. With 0 the plan warns, and `fitResponseSurface` refuses the analysis.

Give the whole plots to the analysis as well:

```matlab
x = splitPlan.CodedRuns;                           % an invented response
ovenError = [1.2 -.8 -1.4 1.0 .2 -.6 .4].';        % shared by the runs of a whole plot
runError = [.2 -.3 .1 .4 -.2 -.1 .3 -.4 .2 -.1 .3 -.2 .1 -.3 ...
    -.2 .1 -.4 .3 .2 -.1 -.3 .4 .1 -.2 .3 -.1 -.2 .3].';
y = 50 + 4*x.Temperature - 2*x.pH - 3*x.Flow.^2 + ovenError(splitPlan.WholePlots) + runError;
splitModel = patworks.doe.fitResponseSurface(reactor, splitPlan.PhysicalRuns, y, ...
    Model="quadratic", WholePlots=splitPlan.WholePlots);
splitModel.VarianceComponents
splitResult = splitModel.analyze();
splitResult.Anova(:, ["Source","DF","DenominatorDF","F","pValue"])
```

[Blocked and split-plot analysis](#blocked-and-split-plot-analysis) explains the
result.

- `HardToChange` **alone**, without `NumWholePlots`, only sorts the runs so that
  equal settings follow each other. That makes one whole plot per setting and
  usually leaves 0 degrees of freedom between them.
- The other families take `WholePlots` instead of `NumWholePlots`: one label per
  run in standard order, with one setting of the hard-to-change factors in each
  whole plot. The runs stay the same; the order and the diagnostics change. A
  Latin hypercube cannot be used, because every run has its own setting.
- `WholePlotVarianceRatio` is the assumed variance between whole plots divided by
  that between runs (default 1). The best plan hardly depends on it.
- With whole plots or block effects the search repeats runs where that helps, so
  leave `Replicates` and `AvoidDuplicates` out.
- `DEfficiency` and `GEfficiency` cannot reach 1 with whole plots. Compare them
  only between plans with the same factors, model, number of runs and whole plots.

## Runs in blocks

When an experiment takes several days or lots of material, the days differ for
reasons you do not study. Tell the plan, and the differences are taken out of the
comparison of the factors.

```matlab
dayLabel = repelem(["day 1";"day 2";"day 3"], 5);  % five runs fit in a day
blocked = patworks.doe.design(two, Family="d-optimal", Model="quadratic", NumRuns=15, ...
    Blocks=dayLabel, BlockEffects="fixed", Seed=1);
blocked.Diagnostics.ResidualDegreesOfFreedom       % 15 runs - 6 terms - 2 for the days = 7

x = blocked.CodedRuns; dayShift = [1.5; -0.5; -1.0];
noise = [.2 -.3 .1 .4 -.2 -.1 .3 -.4 .2 -.1 .3 -.2 .1 -.3 .2].';
y = 40 + 3*x.Temperature - 2*x.pH - 2*x.Temperature.^2 + repelem(dayShift, 5) + noise;
blockModel = patworks.doe.fitResponseSurface(two, blocked.PhysicalRuns, y, ...
    Model="quadratic", Blocks=blocked.Blocks);
blockModel.BlockCoefficients                       % how far each day is from the average
blockResult = blockModel.analyze();
blockResult.Anova(:, ["RowType","Source","DF","SumSq","F","pValue"])
```

- `Blocks` has one label per run in standard order. Without `BlockEffects` it only
  keeps the runs of a block together in the run order. With it, the optimal
  families also spread the settings well over the blocks.
- `BlockEffects="fixed"`: your conclusions are about these blocks, or there are
  few of them. The usual choice.
- `BlockEffects="random"`: the blocks are a sample, and you want to predict a run
  on a new day. It needs five blocks or more to be useful.
- Every other family takes `Blocks` too. A simple and good plan runs each
  replicate as a block: `Replicates=2` with `Blocks=repelem([1;2], n)`, where `n`
  is the number of runs in one replicate.
- Whole plots lie inside blocks. If a day has two oven settings, give `Blocks` and
  `NumWholePlots` together.

### Extend an experiment

There are two ways, for two questions.

- **More runs for a model with more terms.** Let `design` choose them around the runs
  you have, as below.
- **More runs of any kind**, such as the next round of `suggestRuns`, settings of
  your own or confirmation runs: `addRuns` adds them to the plan. The old runs keep
  their IDs, their order and their blocks, so sheets that are filled in stay valid.

Suppose a small factorial with center points showed curvature. Keep its runs as
`ForcedRuns` and let the search add the best new ones for the quadratic model.
Something may have changed in the meantime, so the old and the new runs are two
blocks:

```matlab
start = patworks.doe.design(two, Family="full-factorial", CenterPoints=3, ...
    Model="interactions", Seed=1);                 % 4 corners and 3 center runs
extended = patworks.doe.design(two, Family="i-optimal", Model="quadratic", NumRuns=13, ...
    ForcedRuns=start.PhysicalRuns, Blocks=repelem([1;2], [7;6]), BlockEffects="fixed", Seed=1);
newRuns = extended.PhysicalRuns(extended.RunTypes == "design", :)
[campaign, newSheet] = patworks.doe.addRuns(start, newRuns);
newSheet(:, ["RunID","RoundNumber","Block","RunOrder","Temperature","pH"])
```

`campaign` is the old plan with a second round. `newSheet` lists the six new runs in
random order; `exportPlan(campaign, file, Rounds="last")` writes the same sheet to a
file. Give `joinResults` the sheets of both rounds, and the results come back in the
order of `campaign.PhysicalRuns`:

```matlab
oldSheet = patworks.doe.planRunSheet(start);               % invented results again
curved = @(s) 60 + 0.1*(s.Temperature - 50) - 0.01*(s.Temperature - 50).^2 - 2*(s.pH - 6).^2;
oldSheet.Yield = curved(oldSheet) + 0.2*sin(5*oldSheet.RunOrder);
newSheet.Yield = curved(newSheet) + 0.2*sin(5*newSheet.RunOrder) + 0.8;     % another day
bothRounds = patworks.doe.joinResults(campaign, {oldSheet, newSheet});
fuller = patworks.doe.fitResponseSurface(two, campaign.PhysicalRuns, bothRounds.Yield, ...
    Model="quadratic", Blocks=campaign.Blocks);
```

`campaign.Model` stays the model of the first plan, so state the larger one in the
fit. Without `addRuns` you can also analyse `extended` itself with
`Blocks=extended.Blocks`. Its forced runs come first, so the response is
`[oldY; newY]`, each part in standard order and not in the order of measurement. A
response in the wrong order gives a wrong model and no error.

If the first experiment had whole plots, give `WholePlots` labels for all runs,
the old ones first and as they were made, instead of `NumWholePlots`. That option
divides the runs anew and would describe an experiment that was not done.

## Spread the runs evenly

```matlab
spread = patworks.doe.design(four, Family="latin-hypercube", NumRuns=20, ...
    HypercubeCriterion="maximin", Seed=1);
spread.Provenance.MinDistance                      % closest pair of runs, coded scale
```

A Latin hypercube gives every factor 20 different, evenly spread values. It assumes
no model, which suits simulations, calibration samples that must cover a range,
and flexible models. `HypercubeCriterion="maximin"` also keeps the runs away from
each other, up to 300 runs (more than 100 can take a minute); the default,
`"random"`, does not. For a polynomial model the families above are more
efficient. All factors must be continuous. Added center or forced runs, and
replicates, are outside the even spacing, and a `ConstraintFcn` that removes runs
stops with an error, because the rest would not be a Latin hypercube of the size
you asked for.

## Is the plan good enough?

### Diagnostics

`plan.Diagnostics` judges the plan for the model you stated. Call
`patworks.doe.diagnostics(plan)` again after you change the plan.

| Field | Read it as |
| --- | --- |
| `IsFullRank` | `false`: some terms cannot be estimated. `AliasDirections` shows which combinations. The optimal families and the fit refuse such a model |
| `ResidualDegreesOfFreedom` | Runs left for the error, after the terms and fixed blocks. 0 means no intervals and no tests; aim for at least 4 or 5 |
| `RelativeStandardError` | Standard error of every term (order of `TermNames`) divided by the run-to-run standard deviation |
| `AveragePredictionVariance` | Average variance of the predicted mean over the region, in units of the run-to-run variance. The number to compare plans for prediction |
| `MaxPredictionVariance`, `GEfficiency` | The worst place in the region. It is searched on a grid or sample, so the true maximum can be a little higher, and the true efficiency lower |
| `DEfficiency` | Precision of the coefficients; 1 for an orthogonal two-level plan. Compare it only between plans for the same factors and model |
| `WholePlotDegreesOfFreedom`, `BlockDegreesOfFreedom`, `RunDegreesOfFreedom` | What is left to estimate each variance; `NaN` for a part the plan does not have |
| `Leverage` | Influence of each run on its own fitted value. Near 1: the model passes through that run whatever its result, so repeat it |
| `ConditionNumber`, `NormalizedTermGram` | How strongly the terms are correlated |

`patworks.plot.designSpace(plan)` draws the runs over two factors.

`patworks.doe.predictionError(plan, ResidualSD=s)` gives the standard error of a
prediction in response units before any run is made: `StandardError` against
`Share`, the share of the region in which it is not exceeded. Compare two plans by
this curve; the lower and flatter one is better. A single new run scatters by
`ResidualSD` on top of it. `patworks.app.Experiment(plan)` draws this curve and,
after **Hold this plan**, that of a second plan beside it.

### Would the plan detect the effect?

You need two numbers before the experiment: the standard deviation of repeated
runs, and the smallest effect that would matter to you. `designPower` returns the
chance to find it, for every term:

```matlab
for replicates = 1:3
    trial = patworks.doe.design(factors, Family="full-factorial", ...
        Model="interactions", Replicates=replicates);
    chance = patworks.doe.designPower(trial, ResidualSD=0.5, EffectSize=1);
    fprintf("%2d runs: power %.2f, detectable effect %.2f\n", height(trial.PhysicalRuns), ...
        min(chance.Power), max(chance.DetectableEffect));
end
```

| Runs | Power for a change of 1 (two standard deviations) | Smallest effect found with 80 % probability |
| --- | --- | --- |
| 8 | 0.18 | 5.77 |
| 16 | 0.94 | 0.79 |
| 24 | 1.00 | 0.61 |

Eight runs leave one degree of freedom for the error: all effects can be
estimated, yet hardly any would be found. Sixteen are enough, and more bring
little. A power of 0.8 or more is a common goal.

`EffectSize` is the change of the response over the declared bounds, beyond what
the lower-order terms do:

| Term | An effect of size E means |
| --- | --- |
| `Temperature` | The response changes by E between the two bounds |
| `Temperature:pH` | The effect of Temperature is E larger than its average at the upper bound of pH, and E smaller at the lower bound |
| `Temperature^2` | The middle lies E above or below the mean of the two bounds |
| `Catalyst` | Two labels differ by E, and the others lie midway |
| `mixture` | The response changes by E between the attainable bounds of one part |
| `mixture^2` | Blending two parts bends the response by E away from the weighted average. In a narrow region even strong blending bends it only a little |

Give one value, or one per row of the result. `Coefficients` takes planned model
coefficients instead. A plan without residual degrees of freedom has power `NaN`.
`ResidualSD` is the scatter between runs of the same block or whole plot.

In a split-plot experiment every term has its own error degrees of freedom, `DFE`:

```matlab
splitPower = patworks.doe.designPower(splitPlan, ResidualSD=0.5, EffectSize=1);
splitPower(:, ["Term","DFE","Power"])
```

The hard-to-change factor has few of them and is found less often than the other
factors. More whole plots help it; more runs in each whole plot hardly do. The
result holds for the variance ratios the plan assumes (`WholePlotVarianceRatio`,
`BlockVarianceRatio`). All powers are `NaN` when the plan leaves no degrees of
freedom for one of its variances.

### Which effects can I not tell apart?

```matlab
half = patworks.doe.design(factors, Family="fractional-factorial", ...
    Generators="a b ab", Seed=1);                  % 4 runs instead of 8
A = patworks.doe.aliasMatrix(half)
```

Each row is a term of your model, each column a term that you left out. The 1 in
row Time and column `Temperature:pH` means: if Temperature and pH interact, the
full interaction is added to the estimate of Time. An effect of Time in these four
runs can be either of the two. A 0 means that the estimate is safe, and a value
between them is a partial shift. `Omitted="quadratic"` adds the squares, and
`"purequadratic"` shows them alone. Use it to compare screening plans, and after
the experiment to list what else could explain an active effect. Runs that
separate the candidates settle the question.

## Fit the model and read the analysis

`fitResponseSurface(schema, runs, y)` fits the model by least squares, for one or
more responses (columns of `y`). `y` follows the rows of `runs`. The model is not
taken from the plan: name `Model` again, and `Blocks` or `WholePlots` if there are
any.

`model.analyze()` returns the tables:

- `Coefficients`: estimate, standard error, test and interval of every
  coefficient, on the coded scale. `VIF` is 1 for a term that is not correlated
  with the others; above 5 to 10 the terms are hard to tell apart.
- `Anova`: one row per term, plus the residual, lack of fit and pure error.
  Choose rows by `RowType` rather than by name, since a factor may be called
  `Model`.
- `Blending`: for [mixtures](#mixtures-and-formulations).
- `Statistics`: R², adjusted and predicted R², residual standard deviation and
  the p-value of the lack of fit.
- `Notes`: what is assumed, and why a value is `NaN`. Read them once per
  analysis.

How to read them:

1. **Lack of fit first.** A small p-value means that the model misses something
   that is larger than the scatter of repeats: add terms, or look for a bad run.
   It needs repeated settings. A large p-value is no proof that the model is
   right, only that these runs do not contradict it.
2. **Predicted R².** It is computed by leaving out every run in turn. Much lower
   than R² means that the model depends on single runs or has too many terms. It
   can be negative: the model then predicts worse than the mean.
3. **Terms.** By default each term is tested given all others
   (`SumOfSquares="partial"`). `"sequential"` tests it given the terms before it,
   which depends on their order.
4. **Residuals.** Plot `model.Residuals` against the run order and the fitted
   values. A drift or a funnel breaks the assumptions of every test here:
   independent runs with one constant standard deviation.

To drop terms, name the ones you keep. Keep a main effect when its interaction or
square stays:

```matlab
keep = ismember(plan.ModelInfo.TermNames, ...
    ["Intercept","Temperature","pH","Temperature:pH","Temperature^2"]);
smaller = patworks.doe.fitResponseSurface(factors, plan.PhysicalRuns, yield, ...
    Terms=plan.Terms(keep, :));
table(smaller.TermNames.', smaller.Coefficients, VariableNames=["Term","Coefficient"])
```

The p-values of a model that was chosen with the same data are too optimistic.
Confirm the result with new runs.

**Categories.** The coefficients compare every label with the first one. The rows
of `Anova` do not depend on which label comes first. With products in the model
the two can disagree; use `Anova` to decide whether a factor matters.

`modelMatrix` shows the terms behind a model. Each row of `Terms` holds the
exponents of one term over `BasisNames`, and such a matrix can be given to
`design` and `fitResponseSurface`:

```matlab
[C, info] = patworks.doe.modelMatrix(process, runs, Model="quadratic");
info.TermNames
[effectCoded, ~] = patworks.doe.modelMatrix(process, runs, CategoryCoding="effect");
```

`CategoryCoding="effect"` compares labels with their average instead of the first
label. Fitted models use the default, `"treatment"`.

`model` is a `patworks.doe.ResponseSurfaceModel`. A model saved by version 1.2.0
still predicts; to analyse it, fit it again.

### Predictions and their intervals

`model.predict(runs)` returns the mean and its confidence interval.
`Interval="prediction"` is the wider interval for one new run. Both hold for one
setting and one response at a time, and only if the model is adequate and the
errors are normal, independent and equally large. A model without residual
degrees of freedom predicts but returns `NaN` intervals
(`details.UncertaintyDefined` is `false`).

### Blocked and split-plot analysis

**Fixed blocks** (`Blocks=...`, the default `BlockEffects="fixed"`). Every term is
adjusted for the blocks. The row Blocks shows how much they differ and has no
test. R² counts only the variation inside the blocks. Settings repeated in
different blocks count as repeats for the pure error, after the block differences
are removed (Gilmour and Trinca 2000). Predictions are for an average block. The
analysis assumes that a block shifts all runs by the same amount.

**Whole plots, or random blocks** (`WholePlots=...`, `BlockEffects="random"`).
There are now two or three variances: `VarianceComponents` lists those between
blocks, between whole plots and between runs. They are estimated by restricted
maximum likelihood (REML), and the tests and intervals use the standard errors
and degrees of freedom of Kenward and Roger (1997), which were made for small
experiments. What changes for you:

- `Anova` has one F test per term with its own `DenominatorDF`: few for the
  hard-to-change factor, more for the others. Below 3 the test is unreliable, and
  `Notes` says so. The cure is more whole plots, not more runs in each.
- There are no sums of squares, R² or test of lack of fit. They are `NaN`.
- Whole plots must repeat settings. With one whole plot per setting, the effect of
  the factor and the error of setting it cannot be separated, and the fit stops
  with `patworks:doe:VarianceComponents`.
- A variance can be estimated as zero. PATworks keeps it in the degrees of
  freedom and warns, so that intervals are rather too wide than too narrow. Many
  programs drop it.
- A prediction interval is for a run in a new whole plot and, with random blocks,
  in a new block.
- PATworks computes the degrees of freedom from the expected information matrix of
  the variances. Programs that use the observed one print other degrees of freedom
  and p-values; with few whole plots a p-value near 0.05 can move visibly.

If you make a split-plot experiment and fit it without `WholePlots`, the
hard-to-change factor looks much more certain than it is. This is an easy mistake
to make, because nothing in the data warns you.

## Choose a setting

### Find a setting, see the room around it, confirm it

With several responses you want one setting that serves them all. Say for each
response what you want (`"maximize"`, `"minimize"`, `"target"`, `"limit"` to only
stay within its limits, `"none"`) and give the limits you must keep:

```matlab
climate = patworks.doe.FactorSchema(["Temperature","pH"], Bounds=[20 80; 4 8]);
climatePlan = patworks.doe.design(climate, Replicates=2);
runs = climatePlan.PhysicalRuns;
wobble = 0.3*sin(3*(1:height(runs)).');                    % invented responses
twoResponses = [60 + 0.3*runs.Temperature - 2*runs.pH + wobble, ...
    0.02*runs.Temperature + 0.1*runs.pH + 0.1*wobble];
twoModels = patworks.doe.fitResponseSurface(climate, runs, twoResponses);
limits = [-Inf Inf; -Inf 1.5];
choice = patworks.doe.findBestSetting(twoModels, Goals=["maximize","limit"], Limits=limits);
choice.Setting
region = patworks.doe.goalRegion(twoModels, Limits=limits);
region.SliceShare
newRuns = choice.Predicted + [0.1 0.01; -0.1 -0.01];       % replace by your results
patworks.doe.confirmRuns(twoModels, choice.Setting, newRuns, ResponseNames=["Yield","Impurity"])
```

- `findBestSetting` searches the whole factor space and rounds the result to
  values you can set. A best setting usually lies on a limit, so with the default
  `Require="prediction"` a run there misses that limit about every second time,
  even if the model is right. `Require="interval"` keeps the range of a new run
  inside the limits, at some cost in the goals. If no setting keeps all limits you
  get the one that misses them least, with `AllLimitsMet=false`. Read `Scope`: it
  also names a response that no setting changes. Such a response does not count in
  `Desirability`, which is `NaN` when no response with a goal changes.
- A plan with a limit on combinations: pass `Plan=plan` to `findBestSetting` and
  `goalRegion` too. The model does not know that limit, and without it the setting can
  be one you cannot run. The window below does this for you.
- `goalRegion` shows how much room there is: the part of a slice, and of all
  settings, where every limit is met. It is a statement about the fitted model and
  not a probability; [`designSpaceMC`](#where-are-all-specifications-met) gives that.
- `confirmRuns` compares the average of new runs with the range the model gives for
  it. Inside means that the runs do not contradict the model at this setting. It is
  no proof, and it says nothing about other settings.

`patworks.app.ResponseSurface(plan, results)` does these three steps in a
[window](APPS.md#response-surface), where you change a goal or a limit and see at
once what it costs.

### Compare settings from your own list

`desirability` turns each response into a score from 0 (unacceptable) to 1
(ideal) and combines the scores into one by a weighted geometric mean, so that one
unacceptable response makes the total 0. `optimizeCandidates` does this for the
predictions at a table of settings and returns the best:

```matlab
x = plan.CodedRuns;
impurity = 2 + 0.8*x.Temperature + 0.3*x.Time + 0.1*sin((1:18).');   % invented
both = patworks.doe.fitResponseSurface(factors, plan.PhysicalRuns, [yield impurity], ...
    Model="quadratic");
ranked = patworks.doe.optimizeCandidates(both, settings, Goals=["maximize","minimize"], ...
    Bounds=[60 80; 1 4], Importance=[2 1], TopK=3);
[ranked.PhysicalRuns, array2table(ranked.Prediction, VariableNames=["Yield","Impurity"])]
score = patworks.doe.desirability([74 2.5; 70 1.5], Goals=["maximize","minimize"], ...
    Bounds=[60 80; 1 4])
```

`Bounds` are in response units: the score runs from 0 at one end to 1 at the
other. `"target"` with `Targets` has its best value in between, `Weights` bends
the curve of one response and `Importance` weighs the responses. The numbers are
your decision, not a result of the statistics. Only the settings you list are
compared, `ConstraintFcn` leaves out those that cannot be made, and the scores say
nothing about uncertainty.

### Where are all specifications met?

`designSpaceMC` maps the probability that a future run meets every specification,
over one or two factors. The settings above `MinProbability` form the design space
in the sense of ICH Q8:

```matlab
map = patworks.doe.designSpaceMC(both, [70 Inf; -Inf 2.5], ...
    PlotFactors=["Temperature","pH"], FixedValues=struct("Time",20), ...
    ResponseNames=["Yield","Impurity"], MinProbability=0.9, GridSize=21, NumSimulations=500);
map.BestOperatingPoint
patworks.plotting.plotDesignSpace(map, DesignRuns=plan.PhysicalRuns);
```

Use the default 5000 simulations for a real decision. The probability includes the
uncertainty of the coefficients and the run-to-run scatter (`Mode="mean"` leaves
the latter out), but not what the model misses.

Responses measured on the same runs usually have correlated errors. Fit them as
columns of one model, and they are drawn together from their residual covariance
(Peterson 2004): a predicted run then follows a multivariate t distribution.
Responses in separate models are drawn independently, which gives a wrong
probability when they are correlated. When the residual covariance is singular or
there are fewer residual degrees of freedom than responses, the draws are
independent as well, with the warning `patworks:doe:IndependentResponses`. Models
with whole plots or random blocks are not accepted.

## Which run next?

`suggestRuns` proposes the next runs from the results so far and says when it is
reasonable to stop. You make a round of one or a few runs, add the results, and
ask again. Behind it is a smooth model of the results
([`GaussianProcessModel`](#use-the-smooth-model-by-itself)) that needs no formula.
From the model it works out where a new run is likely to improve the best setting,
and prefers those places. This is called *Bayesian optimisation*.

**Without code:** the page [Next runs](APPS.md#next-runs) of the Response surface
window does the same, once the first runs have results. What this section says about
plans, days, limits and stopping holds there too.

### Plan, or one round after another?

Decide this before the first run. Take a **plan for a second-order model**
([`suggestDesign`](#let-patworks-suggest-the-design)) if

- you can make at least 5 runs more than the model has terms, all at once (terms:
  6, 10, 15, 21 and 28 for 2 to 6 continuous factors), and
- you expect about one bend per factor, or you need the effects of the factors.

Take **`suggestRuns`** if

- runs come one after another or in small rounds anyway,
- only the best setting matters, and
- ridges, plateaus or several peaks are plausible.

This is our judgement of a simulation study: 1,824 experiments on invented processes,
with the same number of runs both ways, made with a research version of this method
and without shifts between days. It is not a tested rule. The differences are in
percent of the range of the response:

| Invented process | Setting found after the last run |
| --- | --- |
| One bend per factor (second order) | Equal on the whole. With little scatter the plan is better by about half a percent |
| Plateau, skewed response, one category | Rounds better by 1 to 2.5 % |
| Curved ridge, two peaks | Rounds better by 12 to 26 %, but they can also end on the lower peak |
| Single experiments | Rounds worse by more than 5 % in 7 of 100, better by more than 5 % in 31 of 100 |

How often each case occurs among real processes nobody knows. A comparison on a
real process, the pulping of wood on pilot scale with 15 runs each way, led to the
same best setting and saved no runs (Rummukainen et al. 2024). Rounds also take
waiting time, which is in none of these numbers. And they do not give you
everything that a plan gives: no effects, no test of lack of fit, no good model of
the whole region, because the runs crowd near the best setting, and no evidence
for a design space.

**If you already have the results of such a plan**, look at the predicted R² of
the second-order model (`Statistics` of `analyze`). Above 0.9 use
[`findBestSetting`](#choose-a-setting) and confirm. From 0.8 to 0.9 this is also
acceptable if nothing suggests a second peak. Below 0.8 go on in rounds from the
runs you have. These bounds were read off one table of the study. They do not hold
for runs that `suggestRuns` has placed.

If you start from nothing and want to go in rounds, let `suggestRuns` choose the
first runs too. They are spread evenly, which suits a search better than the
corners and center points of a classical plan.

### The loop

A round can take days, so the work is saved in between. This part is done once:

```matlab
% Once
factors = patworks.doe.FactorSchema(["Temperature" "pH" "Time"], Bounds=[40 80; 5 8; 20 60]);
names = ["Yield" "Impurity"];
ask = {"Goals", ["maximize" "limit"], "Limits", [-Inf Inf; -Inf 1.3], "WorthwhileGain", 1, ...
    "ResponseUnits", ["%" "mg/L"], "NumRuns", 3, "MaxRuns", 30};
next = patworks.doe.suggestRuns(factors, [], ask{:});                  % 8 first runs
plan = patworks.doe.addRuns(factors, next);
patworks.doe.exportPlan(plan, "round1.csv", ResponseNames=names);
save("study.mat", "plan", "names", "ask")
```

Make the runs in the order of the sheet, type the results into it and save it. To
try the loop without a laboratory, let an invented process fill in the newest sheet:

```matlab
% Instead of a laboratory: an invented process with small run-to-run errors.
newest = "round" + max(plan.RoundNumber) + ".csv";
filled = readtable(newest, TextType="string");
t = filled.Temperature - 62;
p = filled.pH - 6.4;
m = filled.Time - 40;
wobble = 0.3*sin(97*t + 31*p + 7*m);
filled.Yield = round(90 - 0.03*t.^2 - 6*p.^2 - 0.01*m.^2 - 0.05*t.*p + wobble, 1);
filled.Impurity = round(1.08 + 0.02*t + 0.012*m + 0.05*wobble, 2);
writetable(filled, newest);
```

This part is the same after every round. Keep it as a script:

```matlab
% After every round, when the results are in the sheet
load("study.mat")
files = "round" + (1:max(plan.RoundNumber)) + ".csv";
[results, ~, plan] = patworks.doe.joinResults(plan, files);
next = patworks.doe.suggestRuns(plan, results, ask{:});
disp(next.Advice)
if height(next.Settings) > 0                                           % none with "wait", "stop", "budget"
    plan = patworks.doe.addRuns(plan, next);
    file = "round" + max(plan.RoundNumber) + ".csv";
    patworks.doe.exportPlan(plan, file, ResponseNames=names, Rounds="last");
end
save("study.mat", "plan", "names", "ask")
```

`next.Advice` says what to do now. It begins with the action (make these runs, add
the missing results first, stop, or confirm), or with a warning when the numbers
cannot be trusted yet; the action then follows it. `next.Settings` are the runs,
`next.Details` says for each why it is proposed, and `next.Best.Setting` is the
setting recommended now. You may change `next.Settings` before `addRuns`, for
instance to a value that your equipment can really hold. If you run the script
twice without new results it only says "wait", so no harm is done.

Run the last two blocks in turn to see how such an experiment develops. In one
simulated experiment on this process, with shifts between the days, the chance that
nothing better by more than 1 percentage point was left went like this over six
rounds: 12, 26, 62, 83, 96 and 98 %. After the sixth the advice was to stop. Your
numbers will differ. The advice may add that a second-order model describes the runs
as well; for this invented process that is true.

When the advice is to stop, or the 30 runs of `MaxRuns` are used up, make new runs at
the recommended setting:

```matlab
% After "stop" or "budget"
plan = patworks.doe.addRuns(plan, repmat(next.Best.Setting, 3, 1), Type="confirmation");
patworks.doe.exportPlan(plan, "round" + max(plan.RoundNumber) + ".csv", ResponseNames=names, Rounds="last");
save("study.mat", "plan", "names", "ask")
```

Add their results and run the script once more. It compares their average with the
range that the model of the earlier runs gave (`next.Confirmation`), checks the
limits, and says whether you can use the setting.

- **Runs per round.** `NumRuns=1` is the default. One run at a time finds a slightly
  better setting for the same total number; the price of rounds of 3 to 5 was about
  half a percent of the range in the study. Take what suits your laboratory.
- **Runs you can afford.** `MaxRuns=20` counts all runs, also waiting and failed
  ones. The first runs then take at most about half of it, and at the end the
  status is `"budget"`.
- **Units and names** go into the texts only. A response in `%` is spoken of in
  percentage points.
- **Time.** A call takes from a few seconds to a minute. The same data give the same
  answer.

#### A plan you already have

A plan of `design` with results is continued the same way. It has no rounds yet, so
its first pass reads its own sheet. After that the script above runs unchanged:

<!-- not run: a template for a plan of your own -->
```matlab
[results, ~, plan] = patworks.doe.joinResults(plan, "round1.csv");      % its own sheet, filled in
next = patworks.doe.suggestRuns(plan, results, ask{:});
```

Then the `if` block and `save` as in the script; `addRuns` makes round 2.

#### Runs from a spreadsheet

Runs that were made without a plan are put into one first. Read them with
`readtable`; the table for `addRuns` has the columns of the factors only:

```matlab
earlier = table([42; 75; 58; 47; 70; 63], [5.4; 7.6; 6.5; 7.2; 5.6; 7.8], ...
    [61.2; 66.0; 88.9; 71.5; 80.1; 77.4], VariableNames=["Temperature" "pH" "Yield"]);
process = patworks.doe.FactorSchema(["Temperature" "pH"], Bounds=[40 80; 5 8]);
record = patworks.doe.addRuns(process, earlier(:, process.Names), ...
    Block=[1; 1; 1; 2; 2; 2], Randomize=false);                        % made on two days
soFar = table(record.RunIDs, earlier.Yield, VariableNames=["RunID" "Yield"]);
continued = patworks.doe.suggestRuns(record, soFar, Goals="maximize", ResponseUnits="%");
continued.Advice
record = patworks.doe.addRuns(record, continued);
```

At least 5 results are needed, or one more than there are factors if that is more.
If there are fewer, the advice says how many runs to make first.

### What happened to a run

An empty cell in a result column can mean several things. Say which in the column
`State` of the sheet, and the reason in `Note`:

| `State` | Meaning | What follows |
| --- | --- | --- |
| empty | Not made yet, or not measured yet: the run is *waiting* | No new run is placed close to it. It counts in `MaxRuns` |
| `failed` | Made, but it gave nothing usable at this setting: a clogged filter, a solid block | Nothing closer than 2 % of the range is proposed or recommended. It counts in `MaxRuns` |
| `withdrawn` | Made, but the result is known to be wrong, such as a mixed-up sample | The number is not used, also if it stands in the sheet. The setting may be recommended |
| `skipped` | Not made and will not be, or lost for a reason that has nothing to do with the setting | Its place is free again |

- Do you want more runs while others are still being measured? `IgnoreAdvice=true`
  returns runs although the advice is to wait.
- A failed run teaches the model nothing about *why* it failed. If you know the
  reason, give it as a condition (`ConstraintFcn`).
- Do not withdraw a result only because it surprises you. It may be the
  improvement you are looking for. Repeat the run.
- If you had to use another setting than planned, write the setting that was used
  into the sheet. `joinResults` tells you, keeps both (`plan.PhysicalRuns` and
  `plan.MadeRuns`), and the model takes the one that was used.
- Keep the sheets of all rounds and give all of them to `joinResults`. If one is
  left out, `suggestRuns` stops with `patworks:doe:ResultsMissing`.

### Days

Every round becomes a block of its own, and the model allows for a shift between
blocks that is the same for all settings. In simulations with shifts of 20 % of the
range this made the final setting better by 3 to 4 % of the range; without any shift it
did no harm. If a round is made under the same conditions as the one before, for
instance on the same day, say so: `addRuns(plan, next, Block=plan.Blocks(end))`.
With `Blocks="none"` in `suggestRuns` there are no shifts at all. A day that changes
the shape of the response, not only its level, is not caught.

A hard-to-change factor can be kept for a round: `Hold=struct("Temperature", 60)`
proposes runs at 60 °C only, while the recommended setting still refers to the
whole region. This is no split-plot analysis, and plans with whole plots are
refused.

If you fit a second-order model to such runs, pass `Blocks=plan.Blocks` to
`fitResponseSurface`. With fixed blocks, a block of a single run adds nothing to the
other terms. Use `BlockEffects="random"` then, or leave the blocks out if
`next.ModelCheck.BlockSD` is small.

### Limits and chances

The recommended setting has the best expected value among those that keep all limits
with a chance of at least 80 %. Two chances are reported:

- `next.Best.LimitChance`: that the *average* of many runs at the setting keeps the
  limits. This is the 80 %.
- `next.Best.NewRunLimitChance`: that one new run keeps them. For a product where
  every batch must pass, this is the number to look at.

`LimitChance=0.95` asks for a safer setting, which usually costs something in the
goal. Both numbers are calculated from the model, so the confirmation runs have to
show that the limits are kept. Several limited responses count as independent of
each other.

- **A wished value.** If 90 % yield is good enough, make it a limit:
  `Goals="limit", Limits=[90 Inf]`. The search then looks for a setting that
  reaches it safely.
- **Scores**, such as taste from 0 to 5, are allowed. A range can pass the end of
  the scale; read it as cut off there. Do not give the ends of the scale as limits.
- **A response over several orders of magnitude**: give its logarithm, and the
  logarithm of the limits and of the worthwhile gain.
- **A score made from several measurements**: calculate it in MATLAB and add it as a
  column of its own. If the parts have limits of their own, keep them as separate
  responses.

### When to stop

Name the smallest improvement that is worth more runs to you, in the unit of the
response: `WorthwhileGain=1`. It is a decision about cost and not about statistics.
The advice to stop comes when the model gives at least a 95 % chance that no
setting is better than the recommended one by more than this gain, in two rounds
in a row. Without the option the chance is still shown, in `next.Stop.Chance`, but
nobody advises you to stop.

**It is a judgement of the model and not a proof.** No model sees a peak that no
run has come near. How often such a stop was wrong in simulations, for a gain of
10 % of the range and without limits:

| Runs in each round | Wrong stops |
| --- | --- |
| 3, with a [gap run](#one-run-of-the-round-for-the-largest-gap) in every round | fewer than 5 of 100 |
| 3 without it, or 1 | 5 to 10 of 100 |
| Other numbers | not simulated |

Most wrong stops had missed a second peak, and then often by a lot: 20 to 30 % of the
range. The others were near misses, mostly by 11 to 15 %. Among processes with two
peaks and no gap run, 11 of 50 stops were wrong. What helped was a gap run in every round of 3
from the beginning. You can also add runs of your own in the largest gaps (`addRuns`
takes a table with your settings), but this is no safeguard: in our simulations a last
round of 3 runs far away caught a wrong stop no more often than one more ordinary
round did.

- **The advice often does not come.** With 24 to 35 runs in all, the runs were used up
  first in about half of the simulated experiments, and in about 60 of 100 with a gap
  run in every round. With 16 to 18 runs the advice came in only about 1 of 10. With a gain smaller than the scatter of one run it hardly ever comes. Then
  `MaxRuns` ends the work, and the chance tells you what you leave open.
- `Details.Gain` is the improvement expected from a run. It ranks the runs of a
  round. Do not stop because it is small.
- **With a limit** on another response, 2 of 64 stops were wrong by more than the
  gain, and at 8 of 64 the recommended setting broke the limit by more than 1 % of the
  range. This was measured with one run per round, 2 or 3 factors and no shifts
  between days. Rounds of several runs with a limit, as in the example above, were not
  tested. Look at the limited response in the confirmation runs too.
- The advice is given only for kinds of question that were tested: one response to
  maximise or minimise, limits on at most one other response, up to 6 factors, and up
  to 3 with a limit. With several goals or a target you see the chance and decide
  yourself.
- The advice is also held back while the model predicts the runs no better than
  their average, or was wrong about the results of 3 of the last 6 rounds.

### One run of the round for the largest gap

The runs that promise most crowd near the best setting found so far. A second peak
elsewhere then stays unseen. So in a round of 3 or more runs the last one is placed
where it fills the largest gap between all runs so far. Its `Kind` in
`next.Details` is `"spread"`. It is often a poor run by itself; that is its job.

This applies to one response to maximise or minimise without limits, the case that
was tested. We ran `suggestRuns` in 488 simulated experiments with rounds of 3, each
with and without it:

| Wrong stops | With gap run | Without |
| --- | --- | --- |
| 288 experiments of 24 to 35 runs, on new examples of the kinds of surface for which this run was developed | 3 of 118 | 17 of 158 |
| 200 experiments of 16 to 26 runs, on other surfaces | 2 of 66 | 1 of 80 |
| All together | 5 of 184 | 18 of 238 |
| - of these on surfaces with two peaks | 4 of 45 | 11 of 50 |

On the first set it made wrong stops rarer; on the second no gain was seen. It is on
by default because a wrong stop usually costs more than a run or two.

It costs one or two runs more before the advice to stop, which also comes less often. The
setting found at the end was about as good on average. On surfaces with one skewed peak
it was about 1 % of the range worse. When you have fewer than about 20 runs, or know that
there is one peak only, `GapRun=false` is a fair choice. Only
rounds of 3 were simulated; larger rounds have one such run too. `GapRun=false`
switches it off. With limits, a target, several goals, or rounds of one or two runs
there is no gap run, because this was not tested; there make some runs of your own.

The idea of spending a part of each round on spreading out comes from
[ProcessOptimizer](https://doi.org/10.1021/acs.jcim.4c02240) (Bertelsen et al. 2025)
and from [Brownie Bee](https://browniebee.io/), a web page built on it for people who
do not write code. The rule for where the run goes, and when, is our own.

### Use the smooth model by itself

`next.Model` is the fitted model. `patworks.doe.GaussianProcessModel(factors, runs, y)`
fits the same model without suggestions, for instance to a finished plan with a
clear lack of fit. It predicts like a response surface model, and `findBestSetting`,
`goalRegion` and `confirmRuns` accept it:

```matlab
smooth = continued.Model;
[expected, lower, upper] = smooth.predict(continued.Best.Setting, Interval="prediction");
smooth.LengthScales                                % short: the response changes fast
smooth.LeaveOneOut.R2                              % each run predicted from the others
```

With few and noisy runs its ranges are somewhat too narrow: ranges of 95 % held the
result of a new run in 86 to 92 % of the simulated cases. `next.ModelCheck` compares its
error on left-out runs with that of a second-order model, once there are at least 5
runs more than terms. `QuadraticServes="yes"` means that the simpler model serves as
well. "no" is weak evidence: with noisy runs placed by `suggestRuns`, most processes
that truly are of second order get it too.

### What `suggestRuns` does not do

- It does not search for a curve of trade-offs between two goals. State goals,
  limits and `Importance` instead, as for `findBestSetting`.
- It does not take plans with whole plots, noise that grows with the level, costs
  that differ between runs, or data from a related process.
- It removes no doubtful result. It names the run, and you decide.
- Simulated were 2 to 6 factors, 5 to 36 runs, one or two responses and one category
  with three labels. More is allowed but was not tested.
- There is nothing to set for the search itself, such as how much to explore.

The lesson [Coffee, one round after another](../examples/learn/experimentalOptimization.m)
goes through a whole experiment and gives the same number of runs to a plan.
`demoNextRuns` shows one process where a plan serves as well and one where it does
not.

## Run sheets, records and spectra

`exportPlan` writes the run sheet. With `ResponseNames` it adds an empty column for
each result; `joinResults` reads the filled sheet back, in the order of the plan
whatever the order of the rows:

```matlab
sheetFile = string(tempname) + ".csv";
patworks.doe.exportPlan(climatePlan, sheetFile, ResponseNames=["Yield","Impurity"]);
filled = patworks.doe.planRunSheet(climatePlan);           % instead of filling in the file
filled.Yield = twoResponses(filled.StandardOrder, 1);
[results, info] = patworks.doe.joinResults(climatePlan, filled);
info.NumMeasured
delete(sheetFile)
```

It accepts decimal points and decimal commas and refuses a number that can be read
in two ways, naming the run and the column. An empty cell means not measured.

An experiment in [rounds](#which-run-next) has one sheet per round.
`exportPlan(plan, file, Rounds="last")` writes the new runs only, and
`joinResults(plan, files)` reads all sheets together. Such sheets have three more
columns: `RoundNumber`, `State` ([what happened to the run](#what-happened-to-a-run))
and `Note`. If two sheets give different values for one run, `joinResults` stops and
names them. `Conflicts="last"` takes the later one instead, which is the way to
correct a value in a new file. The third output is the plan with the state of every
run and the settings that were really used (`MadeRuns`).

```matlab
patworks.doe.exportPlan(climatePlan, "run_sheet.csv");    % for the laboratory
patworks.doe.exportPlan(climatePlan, "plan_record.json"); % how the plan was made
spectra = filled.Yield.*exp(-((1:50) - 25).^2/50);        % invented, in execution order
[X, association] = patworks.doe.joinSpectra(climatePlan, filled.RunID, spectra);
size(X)                                            % one row per run, standard order
```

`exportPlan` never overwrites a file, and the folder must exist. The JSON file
holds the factors, model terms, potential terms, error structure, diagnostics and
how the plan was generated. It is a record; save fitted models in a MAT file.

`joinSpectra` matches spectra to runs by `RunID`, never by row number or factor
setting. Missing and unknown IDs are errors. So is an ID that occurs twice, unless
you ask for the average with `Replicates="mean"`: that averages repeated
measurements of one run and has nothing to do with replicated runs, which have
their own IDs.

## Which wavelengths respond to a process factor?

With a balanced experiment in one or two factors, ASCA (ANOVA simultaneous
component analysis, [Smilde et al. 2005](https://doi.org/10.1093/bioinformatics/bti476))
splits the spectra into the grand mean, the effect of each factor, their
interaction and the residual, and describes each part by a PCA.

```matlab
material = repelem(["A";"B";"C"], 4);
temperature = repmat([20; 20; 40; 40], 3, 1);
design = table(material, temperature, VariableNames=["Material","Temperature"]);
wl = linspace(0, 1, 60);                           % band at 0.3: material; 0.7: temperature
S = exp(-((wl - 0.3)/0.05).^2).*(material == "B") + ...
    0.5*exp(-((wl - 0.7)/0.05).^2).*(temperature == 40) + 0.01*sin((1:12).'*wl*7);
r = patworks.doe.asca(S, design, NumComponents=2);
r.Summary
effectAtEachWavelength = r.Effects(1).Matrix;
reconstructed = r.GrandMean + sum(cat(3, r.Effects.Matrix), 3).*r.Scale;
```

Every combination of levels must occur equally often. Numbers in the design table
are levels, not a scale. `Scale=true` gives each variable unit standard deviation
first. `NumComponents` affects only the scores and loadings; the effect matrices
are complete. Two factors without replicates leave no residual. The shares in
`Summary` describe how the variation is divided; there is no permutation test and
no model for repeated measures. `demoASCADesign` shows the plots.

## Limits, and what is not offered

- What `suggestRuns` leaves out is listed [there](#what-suggestruns-does-not-do).
- A plan is good for the model you state. If the truth is more complicated, only
  extra runs, center points and the test of lack of fit can show it.
- Optimal plans come from a search with several starts, without a proof that they
  are the best (`Provenance.GlobalOptimumCertified` is `false`).
- **Taguchi designs** (inner and outer arrays, signal-to-noise ratios) are not
  offered. To make a process robust, put the disturbances you can control in the
  experiment into the same plan as ordinary factors, and look for interactions
  between them and the process factors.
- **Supersaturated designs** (fewer runs than factors) are not offered. Use a
  Plackett–Burman plan, or group factors that you expect to act alike.
- **Strip-plot** (crossed) and split-split-plot experiments cannot be analysed;
  whole plots must lie inside blocks.
- `designSpaceMC` does not take models with whole plots or random blocks.
- Settings on the boundary of a `ConstraintFcn` are not found for you; list them
  in `Candidates`.
- The models are polynomials up to the terms you list. For responses that are
  counts, fractions near 0 or 1, or that span several orders of magnitude,
  transform the response first (for example the logarithm).

The generators and the search are PATworks' own, written from the publications
below. Where the Statistics and Machine Learning Toolbox is installed, the test
suite compares them with `fracfact`, `ccdesign`, `bbdesign` and `candexch`. On 12
problems with 5 seeds each, the D-optimal plans had 99.9 % to 101.5 % of the
D-efficiency of those of `candexch`; the test requires at least 98 %.

## References

Books that explain the ideas with examples:

- Goos, P. and Jones, B. (2011). *Optimal Design of Experiments: A Case Study
  Approach*. Wiley.
- Myers, R.H., Montgomery, D.C. and Anderson-Cook, C.M. (2016). *Response Surface
  Methodology*, 4th ed. Wiley.
- Atkinson, A.C., Donev, A.N. and Tobias, R.D. (2007). *Optimum Experimental
  Designs, with SAS*. Oxford University Press.

Designs:

- Plackett, R.L. and Burman, J.P. (1946). The design of optimum multifactorial
  experiments. *Biometrika* 33, 305–325.
- Box, G.E.P. and Wilson, K.B. (1951). On the experimental attainment of optimum
  conditions. *J. R. Stat. Soc. B* 13, 1–45.
- Box, G.E.P. and Hunter, J.S. (1957). Multi-factor experimental designs for
  exploring response surfaces. *Ann. Math. Statist.* 28, 195–241.
- Box, G.E.P. and Behnken, D.W. (1960). Some new three level designs for the
  study of quantitative variables. *Technometrics* 2, 455–475.
- Box, G.E.P. and Hunter, J.S. (1961). The 2^(k-p) fractional factorial designs.
  *Technometrics* 3, 311–351 and 449–458.
- Jones, B. and Nachtsheim, C.J. (2011). A class of three-level designs for
  definitive screening in the presence of second-order effects. *J. Quality
  Technology* 43, 1–15.
- Jones, B. and Nachtsheim, C.J. (2013). Definitive screening designs with added
  two-level categorical factors. *J. Quality Technology* 45, 121–129.
- Scheffé, H. (1958). Experiments with mixtures. *J. R. Stat. Soc. B* 20,
  344–360.
- Scheffé, H. (1963). The simplex-centroid design for experiments with mixtures.
  *J. R. Stat. Soc. B* 25, 235–263.
- McLean, R.A. and Anderson, V.L. (1966). Extreme vertices design of mixture
  experiments. *Technometrics* 8, 447–454.
- McKay, M.D., Beckman, R.J. and Conover, W.J. (1979). A comparison of three
  methods for selecting values of input variables in the analysis of output from
  a computer code. *Technometrics* 21, 239–245.
- Morris, M.D. and Mitchell, T.J. (1995). Exploratory designs for computational
  experiments. *J. Stat. Planning and Inference* 43, 381–402.
- Cook, R.D. and Nachtsheim, C.J. (1980). A comparison of algorithms for
  constructing exact D-optimal designs. *Technometrics* 22, 315–324.
- Hardin, R.H. and Sloane, N.J.A. (1993). A new approach to the construction of
  optimal designs. *J. Stat. Planning and Inference* 37, 339–369.
- DuMouchel, W. and Jones, B. (1994). A simple Bayesian modification of
  D-optimal designs to reduce dependence on an assumed model. *Technometrics*
  36, 37–47.
- Atkinson, A.C. and Donev, A.N. (1989). The construction of exact D-optimum
  experimental designs with application to blocking response surface designs.
  *Biometrika* 76, 515–526.
- Goos, P. and Vandebroek, M. (2003). D-optimal split-plot designs with given
  numbers and sizes of whole plots. *Technometrics* 45, 235–245.
- Jones, B. and Goos, P. (2012). I-optimal versus D-optimal split-plot response
  surface designs. *J. Quality Technology* 44, 85–101.

Runs one after another:

- Letham, B., Karrer, B., Ottoni, G. and Bakshy, E. (2019). Constrained Bayesian
  optimization with noisy experiments. *Bayesian Analysis* 14, 495–519.
- Ament, S. et al. (2023). Unexpected improvements to expected improvement for
  Bayesian optimization. *Advances in Neural Information Processing Systems* 36.
- Rasmussen, C.E. and Williams, C.K.I. (2006). *Gaussian Processes for Machine
  Learning*. MIT Press.
- Bertelsen, S., Carlsen, S., Furbo, S., Nielsen, M.B., Obdrup, A. and Taaning, R.
  (2025). ProcessOptimizer, an open-source Python package for easy optimization of
  real-world processes using Bayesian optimization: showcase of features and example
  of use. *J. Chem. Inf. Model.* 65, 1702–1707. Related work: a similar tool in
  Python, on which the web page Brownie Bee is built.
- Rummukainen, H. et al. (2024). Traditional or adaptive design of experiments? A
  pilot-scale comparison on wood delignification. *Heliyon* 10, e24484.

Analysis:

- Patterson, H.D. and Thompson, R. (1971). Recovery of inter-block information
  when block sizes are unequal. *Biometrika* 58, 545–554.
- Kenward, M.G. and Roger, J.H. (1997). Small sample inference for fixed effects
  from restricted maximum likelihood. *Biometrics* 53, 983–997.
- Gilmour, S.G. and Trinca, L.A. (2000). Some practical advice on polynomial
  regression analysis from blocked response surface designs. *Commun. Stat.
  Theory Methods* 29, 2157–2180.
- Cohen, J. (1988). *Statistical Power Analysis for the Behavioral Sciences*, 2nd
  ed. Lawrence Erlbaum.
- Derringer, G. and Suich, R. (1980). Simultaneous optimization of several
  response variables. *J. Quality Technology* 12, 214–219.
- Peterson, J.J. (2004). A posterior predictive approach to multiple response
  surface optimization. *J. Quality Technology* 36, 139–153.
- Smilde, A.K. et al. (2005). ANOVA-simultaneous component analysis (ASCA).
  *Bioinformatics* 21, 3043–3048.
