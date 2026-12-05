# University of Copenhagen chemometrics algorithms

Several PATworks methods were adapted from MATLAB algorithms published by the
Chemometrics group at the University of Copenhagen (KU; Department of Food
Science, formerly KVL/LIFE) on <https://ucphchemometrics.com/algorithms/>:

- `patworks.decomposition.orthomax`, `RotatedPCA` and `RotatedPredictor`
  (orthomax/varimax rotation; Clarkson & Jennrich 1988),
- `patworks.decomposition.SparsePCA` (Zou, Hastie & Tibshirani 2006),
- `patworks.modelSelection.bootstrapPCA` and `bootstrapPLS` with BCa
  (bias-corrected and accelerated) intervals (Efron & Tibshirani 1993).

## Terms of the source pages

The algorithms pages state:

> All downloadable material listed on these pages is available for public use.
> Please note that while great care has been taken, the software, code and data
> are provided "as is" and that Q&T, LIFE, KU does not accept any responsibility
> or liability.

The PATworks versions are native MATLAB rewrites (value classes, argument
validation, PATworks pipelines and parallel scheduling). Credit for the
methods belongs to their authors and to the KU Chemometrics group (Rasmus Bro
et al.); please cite the method papers when you use them.

## Other literature-based methods

`VSN` (variable sorting for normalization; Rabatel et al. 2020), `SBC` (science-based calibration; Marbach 2005), `limitOfDetection`
(Allegrini & Olivieri 2014) and `correctBias` (bias/slope transfer correction)
are implemented from their cited publications.

Public-study dataset credits are in `PUBLIC_STUDIES_NOTICE.md`, IKPLS credits
in `IKPLS_NOTICE.txt`, colormap credits in `COLORMAPS_NOTICE.txt`, and the
upstream chemotools MIT notice in `CHEMOTOOLS_LICENSE.txt`.
