# Public study data and author credits

PATworks includes plain numeric versions of these research datasets for its
examples and Learn lessons. Conversion preserves the observations, response
values and documented selections. Dataset authors retain their credits and
source terms. The toolbox's code license does not replace those terms.

## Beer

Credit Lars Nørgaard and the Chemometrics Group at KVL, now the University
of Copenhagen. The reference extract measurements are credited to Carlsberg
A/S. The data come from the original public iToolbox `nirbeer.mat` file,
linked by the university's [Algorithms page](https://ucphchemometrics.com/186-2/algorithms/).

L. Nørgaard, A. Saudland, J. Wagner, J. P. Nielsen, L. Munck and
S. B. Engelsen (2000), *Interval Partial Least-Squares Regression (iPLS):
A Comparative Chemometric Study with an Example from Near-Infrared
Spectroscopy*, Applied Spectroscopy 54(3), 413–419.
[DOI](https://doi.org/10.1366/0003702001949500).

The supplied 40 calibration and 20 test observations, 400:2:2250 nm
coordinates, and extract responses in % Plato are unchanged. The split is
the study's systematic split; no new acquisition identity is inferred.
The author distribution permits public use with its citation and as-is
terms. Its original README is retained in `BEER_PUBLIC_README.html.txt`.

## Iris

Credit Edgar Anderson and R. A. Fisher. The source is the corrected
`bezdekIris.data` in the [UCI Iris archive](https://archive.ics.uci.edu/dataset/53/iris),
under [Creative Commons Attribution 4.0](https://creativecommons.org/licenses/by/4.0/).

Fisher, R. (1936), *Iris* [Dataset], UCI Machine Learning Repository.
[DOI](https://doi.org/10.24432/C56C76).

Only the file representation changes to a numeric MAT struct. The 150 rows,
four measurements in centimetres and three species labels retain their
source order. The corrected measurements at rows 35 and 38 are preserved.


## Corn

Credit **Cargill** for the measurements and **Mike Blackburn** for making
them available, with distribution by Eigenvector Research. The public
archive is linked from [Eigenvector's data page](https://eigenvector.com/resources/data-sets/).
Its original information text is retained in `CORN_PUBLIC_INFORMATION.txt`.

All 80 rows, the three m5/mp5/mp6 instrument blocks, 700 wavelengths and
four reference responses retain their numeric values and order. The
moisture, oil, protein and starch responses retain their source units;
PATworks does not infer a concentration conversion.

## Dorrit fluorescence mixtures

Credit **Dorrit Baunsgaard** for the measurements and **Rasmus Bro** and
the University of Copenhagen Chemometrics group for the public data
distribution. Sources: [Dorrit EEM](https://ucphchemometrics.com/dorrit-eem/)
and the university's [dataset terms](https://ucphchemometrics.com/datasets/).
The original README and its copyright/terms are retained in
`DORRIT_PUBLIC_README.html.txt`.

Jordi Riu and Rasmus Bro (2003), *Jack-knife technique for outlier detection
and estimation of standard errors in PARAFAC models*, Chemometrics and
Intelligent Laboratory Systems 65(1), 35–49.
[DOI](https://doi.org/10.1016/S0169-7439(02)00090-4).

The public archive's own inclusion vectors select 23 samples, emission
coordinates 251:2:481 nm and excitation coordinates 230:5:315 nm. These
produce the 23-by-116-by-18 tensor used in the lessons, without interpolation,
imputation or signal scaling. Sample codes and original array row numbers
remain separate. The downloadable array, rather than differing historical
landing-page dimensions, determines the recorded coordinates.

## Pharmaceutical Tablets (IDRC 2002 Chambersburg NIR Shootout)

Credit **Foss NIRSystems** (Silver Spring, MD) and the **IDRC 2002
(Chambersburg) Shootout** organizers, with archive distribution by
Eigenvector Research and OneButtonChemometrics.

The study consists of diffuse near-infrared transmission spectra (`600:2:1898 nm`,
`650` channels) of intact pharmaceutical tablets collected on two Foss
Multitab spectrometers (`Blocks.Calibrate1/2`, `Validate1/2`, `Test1/2`).
Each tablet carries an active-ingredient assay reference in the range `152–239 mg`
(nominal `200 mg`, estimated HPLC reference precision `± 1.3 mg`), plus
tablet weight (`mg`) and hardness (`kp`). The supplied partition preserves
`195` calibration tablets (`X`, `y`, matching `tablets.pdf`), `460` external
test tablets on Primary Instrument 1 (`XTest`, `yTest`) and Secondary Instrument 2
(`XTest2`), plus the `40` paired transfer standards (`TransferStandards.Primary`
and `TransferStandards.Secondary`) and full `Blocks` (`Calibrate1/2`, `Validate1/2`,
`Test1/2`).

## Milled Barley Protein

Credit **Lars Munck** and **Birthe Møller Jespersen** (University of
Copenhagen Chemometrics). Distributed in the OneButtonChemometrics benchmark
collection.

The dataset comprises `308` assayed calibration NIR spectra and `80`
unassayed validation spectra (`1100:2:2498 nm`, `700` channels) of milled
barley seeds spanning three barley mutants (`1 = N+` normal, `2 = P` protein
mutant, `3 = C` carbohydrate mutant, `0 = other`) grown across three
environments (`G = Greenhouse`, `O = Outdoor pots`, `F = Field`), paired with
Kjeldahl reference protein (`%`). Sample identifiers and parsed
`GrowthLocation` labels are preserved so repeated sample codes remain
grouped during cross-validation.

## Straw Enzymatic Sugar Release

Credit **Jane Lindedam** (University of Copenhagen Chemometrics). Distributed
in the OneButtonChemometrics benchmark collection.

Collected across `9` European field locations (`Abed`, `Fyn`, `Holstebro`,
`Hornsherred`, `Rothamsted`, `Sejet`, `Søtoften`, `Tystofte`, `Taastrup`)
and `3` harvest years (`2006`, `2007`, `2008`) to estimate bioenergy sugar
potential (enzymatic glucose/xylose release) rapidly by Vis-NIR (`400–1098 nm`
visible range + `1100–2496 nm` NIR range). All `909` assayed calibration
samples and `203` unassayed validation samples are retained on the `1,049`
finite channels (`400:2:2496 nm`); detector endpoint `2498 nm` containing
`NaN` entries is excluded and recorded in `DroppedNaNWavelengthsNm`.

## Bioreactor Glucose Vibrational Spectra

The PATworks author's own data (`XY_glc`), redistributed with PATworks. It is also distributed in the OneButtonChemometrics benchmark collection.

The file holds `786` vibrational spectra (`357:1:3085 cm⁻¹`, `2,729` channels)
of `37` bioreactor batches, paired with reference glucose concentrations
(`0.1–47.8 g/L`). The code that starts each `SampleIDs` entry names the batch.
`BatchID` (`1..5`) numbers sets of batches, not batches: sets 1 and 2 hold the
same `22` batches, sets 3, 4 and 5 hold `4`, `9` and `2` others. `58` spectra
are stored twice with the same `SampleIDs` entry, `54` of them with two
different references and `24` with one copy in set 1 and one in set 2.
`patworks.datasets.load("glucose")` returns `728` rows: each spectrum once, with
the mean of its references, the batch as `Batch` and the set as `Set`.
`patworks.datasets.loadStudy("glucose")` returns the file as stored.

## Provenance and conversion

`+patworks/+datasets/data/studies/catalog.json` records each source URL,
credit, citation, selection, source hash and converted-resource hash.
`tools/preparePublicStudies.py` creates the plain numeric/cell/struct MAT
resources; it is a development tool and is not needed to load the data.
No PLS_Toolbox DataSet class, provider, executable or registration step is
required by `patworks.datasets.loadStudy`.
