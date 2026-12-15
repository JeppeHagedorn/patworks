function states = classificationStates()
    %classificationStates - Gallery states of the Classification app window
    %   STATES = appGallery.classificationStates() returns the gallery states of this
    %   window as a struct array of appGallery.entry elements; see
    %   appGalleryStates for the fields. One file per window, so that the
    %   builders of different windows do not edit the same file.
    %
    %   Example:
    %       states = appGallery.classificationStates();
    %       disp([states.Name].')
    %
    %   See also appGalleryStates, appGallery.entry

    states = [ ...
        appGallery.entry("class-plsda-cv", ...
            "Classification window on coffee (45 calibration and 15 test spectra, three countries; recipe SNV) after Run cross-validation: PLS-DA, CV error (1 - balanced accuracy) over 1-10 components with the fold range and the fit error, 3 components chosen; confusion matrix of the CV predictions with the per-class report (sensitivity, specificity, precision, F1) under it; LV 1 vs LV 2 scores by true class, test rows squares.", ...
            "app", @coffeeClasses, @(data, position) classPLSDAState(data, position))
        appGallery.entry("class-simca-coomans", ...
            "SIMCA on iris (120 calibration, 30 test rows) after Run cross-validation: Coomans plot of versicolor vs virginica with the coral class limits at 1, test rows squares, a test sample clicked (named with its true class and the classes that accept it); confusion of the test rows with a Not assigned column and the per-class-model report (sensitivity, specificity, several).", ...
            "app", @irisWithTest, @(data, position) classSIMCAState(data, position))
        appGallery.entry("class-svmda-2d", ...
            "2-D tuning: SVM-DA (rbf) on iris (120 calibration, 30 test rows) with C × KernelScale (5 × 9 = 45 pairs) after Run cross-validation; heatmap of the CV error (1 - balanced accuracy) with the value in every cell, the lowest pair marked and chosen (framed); confusion and class scores of the chosen pair.", ...
            "app", @irisWithTest, @(data, position) classSVMDA2DState(data, position))

        ];
end

function app = openClassification(position, varargin)
    app = patworks.app.Classification(varargin{:}, Position=position, Visible="off");
end

function app = classPLSDAState(data, position)
    app = openClassification(position, data, Recipe=patworks.Pipeline({patworks.preprocessing.SNV()}));
    runCrossValidation(app);
    setValue(app, 3);
end

function app = classSIMCAState(data, position)
    app = openClassification(position, data, Estimator="SIMCA");
    runCrossValidation(app);
    setClassPair(app, "versicolor", "virginica");
    showReport(app, "test");
    highlightSample(app, 135);
end

function app = classSVMDA2DState(data, position)
    app = openClassification(position, data, Estimator="SVMDA");
    setTuning2D(app, true);
    setGrid(app, -1, 3, 5);
    runCrossValidation(app);
    useSuggestion(app, "lowest");
end

function data = coffeeClasses()
    % Coffee spectra by country of origin; every fourth spectrum a test row.
    [X, labels, info] = patworks.datasets.loadCoffee(Output="matrix");
    roles = repmat("calibration", size(X, 1), 1);
    roles(4:4:end) = "test";
    samples = table(categorical(labels(:)), roles, 'VariableNames', {'Class', 'Role'});
    data = patworks.SpectralData(X, Axis=info.Axis, Samples=samples, Name="Coffee origin");
end

function data = irisWithTest()
    % Iris with every fifth sample a test row.
    data = patworks.datasets.load("iris");
    samples = data.Samples;
    samples.Role = repmat("calibration", data.NumSamples, 1);
    samples.Role(5:5:end) = "test";
    data = patworks.SpectralData(data.X, Axis=data.Axis, Samples=samples, Name="iris");
end
