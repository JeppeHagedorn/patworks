%[text] # Fluorescence landscapes: PARAFAC, Tucker and unfolded PCA
%[text] An excitation-emission matrix (EEM) records fluorescence intensity for every pair of excitation and emission wavelengths, so a set of samples forms a three-way array: samples $\\times$ emission $\\times$ excitation. If each fluorophore contributes *its amount* $\\times$ *its emission spectrum* $\\times$ *its excitation spectrum*, the array is trilinear and PARAFAC can recover those spectra directly. Tucker relaxes that assumption, and unfolded PCA ignores the three-way structure altogether. This sheet fits all three on training samples and compares what they find and how well they describe samples they have not seen.
%[text] Data: the public Dorrit fluorescence study (Dorrit Baunsgaard; distributed by Rasmus Bro, University of Copenhagen; Riu and Bro, Chemometr. Intell. Lab. Syst. 65 (2003) 35-49): mixtures of four fluorophores, 23 included samples, emission 251-481 nm, excitation 230-315 nm. It is the only bundled multiway study, and multiway models take numeric arrays, so it is loaded as the original struct with `loadStudy`.
%[text:tableOfContents]{"heading":"Outline"}
%%
%[text] ## 1. Load the tensor
%[text] Samples are mode 1, emission mode 2 and excitation mode 3; `Axes` holds the coordinates of each mode. The sample codes are the original numbering of the study, which excluded four samples.
s = patworks.datasets.loadStudy("dorrit");
X = s.Tensor;
emission = s.Axes{2};
excitation = s.Axes{3};
fprintf("%d samples x %d emission x %d excitation wavelengths\n", size(X, 1), size(X, 2), size(X, 3));
%%
%[text] ## 2. Hold out complete samples
%[text] The first three quarters of the samples train the models; the rest are held out with all their wavelengths, because a model is used on whole new landscapes, never on missing cells of a known one. The split follows the file order.
n = size(X, 1);
train = (1:floor(0.75 * n)).';
test = (numel(train) + 1:n).';
training = X(train, :, :);
heldout = X(test, :, :);
%%
%[text] ## 3. Fit three models to the training samples
%[text] - **PARAFAC** (CP) with 2 components: each component is one pair of emission and excitation spectra, scaled by an amount per sample. The solution is unique up to scaling and order, which is why its loadings can be read as spectra.
%[text] - **Tucker** with ranks 2, 3 and 3: separate bases per mode, combined through a core array that lets every emission pattern interact with every excitation pattern. More flexible, no longer unique.
%[text] - **Unfolded PCA** with 2 components: each landscape is flattened to one long vector, so any shape is allowed and the two-way structure is lost.
%[text] PARAFAC models the landscapes as measured (it does not centre by default), so its loadings can be read as spectra; Tucker and unfolded PCA centre the data on the training mean. The ranks are fixed for illustration; the study contains four fluorophores, and the exercises try more components.
cp = patworks.multiway.PARAFAC(NumComponents=2, SampleMode=1).fit(training);
tucker = patworks.multiway.Tucker(Ranks=[2 3 3], SampleMode=1).fit(training);
unfolded = patworks.multiway.MultiwayPCA(NumComponents=2, SampleMode=1).fit(training);
fprintf("PARAFAC: %d iterations, stopped by %s\n", cp.NumIterations, cp.TerminationReason);
%%
%[text] ## 4. What spectra did PARAFAC find?
%[text] One line per component in each mode. A chemically meaningful component looks like a fluorescence spectrum: smooth, mostly one-signed, emission at longer wavelength than excitation. Signs and scales are a convention of the fit (a component can be flipped in two modes at once without changing the model), and with fewer components than fluorophores a loading may mix several compounds.
emissionLoadings = patworks.plot.multiwayLoadings(cp, Mode=2, Axis=emission, AxisLabel="Emission (nm)");
excitationLoadings = patworks.plot.multiwayLoadings(cp, Mode=3, Axis=excitation, ...
    AxisLabel="Excitation (nm)");
%%
%[text] ## 5. How well do the models describe new samples?
%[text] Each held-out landscape is projected onto the fitted patterns (`transform`, without refitting) and rebuilt (`inverseTransform`). The relative error is $\\|X - \\hat{X}\\| / \\|X\\|$ over all held-out cells. The second column counts the fitted loading values of each model, a rough measure of flexibility: a more flexible model is expected to reconstruct better, so a low error alone does not make it the better description.
cpScores = cp.transform(heldout);
cpFit = cp.inverseTransform(cpScores);
tuckerScores = tucker.transform(heldout);
tuckerFit = tucker.inverseTransform(tuckerScores);
pcaScores = unfolded.transform(heldout);
pcaFit = unfolded.inverseTransform(pcaScores);

relativeError = @(fitted) norm(heldout(:) - fitted(:)) / norm(heldout(:));
J = numel(emission);
K = numel(excitation);
heldoutErrors = table(["PARAFAC"; "Tucker"; "Unfolded PCA"], ...
    [relativeError(cpFit); relativeError(tuckerFit); relativeError(pcaFit)], ...
    [2 * (J + K); 3 * (J + K) + 2 * 3 * 3; 2 * J * K], ...
    'VariableNames', ["Model", "HeldOutRelativeError", "LoadingValues"])
%%
%[text] ## 6. What does PARAFAC miss?
%[text] The residual landscape of the first held-out sample shows where the trilinear model fails: orange cells are over-estimated, blue cells under-estimated, white cells fit. Diagonal ridges where emission is close to the excitation wavelength (or to twice it) are Rayleigh scatter, which is not trilinear and is usually removed before modelling; broad structure elsewhere points to a missing component.
residual = squeeze(heldout(1, :, :) - cpFit(1, :, :));
residualPlot = patworks.plot.landscape(residual, XAxis=excitation, YAxis=emission, ...
    XLabel="Excitation (nm)", YLabel="Emission (nm)", ColorLabel="Residual intensity", ...
    Diverging=true, Title="PARAFAC residual, held-out sample " + string(s.SampleIDs(test(1))), ...
    Subtitle="Observed minus reconstructed landscape");
residualFigure = residualPlot.Figure;
learnResult = struct('Name', "fluorescenceMultiwayModels", 'Status', "passed", ...
    'Metrics', struct('IncludedSamples', n, 'TrainingSamples', numel(train), 'TestSamples', numel(test), ...
        'SampleMode', cp.SampleMode, 'EmissionChannels', J, 'ExcitationChannels', K, ...
        'CPComponents', cp.NumComponents, 'CPHeldoutRelativeError', heldoutErrors.HeldOutRelativeError(1), ...
        'TuckerHeldoutRelativeError', heldoutErrors.HeldOutRelativeError(2), ...
        'PCAHeldoutRelativeError', heldoutErrors.HeldOutRelativeError(3), ...
        'CPIterations', cp.NumIterations, 'CPConverged', cp.Converged, ...
        'CPStopReason', string(cp.TerminationReason)), ...
    'Figures', [emissionLoadings.Figure, excitationLoadings.Figure, residualFigure], ...
    'Rows', struct('Train', train, 'Test', test), ...
    'Models', struct('CP', cp, 'Tucker', tucker, 'PCA', unfolded), ...
    'Predictions', struct('CPScores', cpScores, 'TuckerScores', tuckerScores, 'PCAScores', pcaScores), ...
    'TestSampleIDs', s.SampleIDs(test), 'OriginalTestRows', s.OriginalRows(test));
%%
%[text] ## Recap
%[text] - A set of excitation-emission landscapes forms a three-way array; PARAFAC assumes it is trilinear, and its loadings are unique up to scaling and order, so they can be read as spectra.
%[text] - Tucker relaxes the trilinear assumption through a core array and is no longer unique; unfolded PCA flattens each landscape and loses the two-way structure.
%[text] - Hold out whole samples and compare how well models reconstruct unseen landscapes, remembering that a more flexible model is expected to reconstruct better.
%[text] - Residual landscapes show where a model fails: diagonal ridges near the excitation wavelength (or twice it) are Rayleigh scatter, while broad structure elsewhere points to a missing component.
%%
%[text] ## Try this
%[text] - Fit PARAFAC with 3 and 4 components. Do the new loadings still look like spectra, or do two components start to mirror each other (a sign of too many components)?
%[text] - Remove the scatter region before fitting (set the cells with emission below excitation + 20 nm to zero in `X`) and look at the residual again.
%[text] - Compare `cp.TrainingScores` with the known concentrations in `s.Responses(train, :)`: which component tracks which compound?

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"inline"}
%---
