function result = demoNeuralNetworks(options)
    %demoNeuralNetworks - Neural networks against PLS on beer spectra, and autoencoder novelty
    %   RESULT = demoNeuralNetworks fits PLS, an MLP on PCA scores and a 1-D
    %   convolutional network (CNN1D) to the 40 beer calibration spectra
    %   and predicts the 20 test beers (step 1), shows the CNN's training
    %   and validation losses with the epoch early stopping kept (step 2),
    %   and trains an autoencoder whose reconstruction error separates
    %   test beers from test beers with an added baseline (step 3). Step 4
    %   repeats that comparison with a convolutional autoencoder
    %   (ConvAutoencoder) and draws one of its reconstructions. With 40
    %   spectra PLS is the model to beat; the networks are trained on the
    %   native backend with small epoch counts so the demo runs in seconds.
    %
    %   RESULT = demoNeuralNetworks(Visible="off") hides figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.regression.MLP, patworks.regression.CNN1D,
    %       patworks.decomposition.Autoencoder, patworks.decomposition.ConvAutoencoder,
    %       patworks.regression.PLS
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    d = patworks.datasets.load("beer");
    cal = d.role("calibration");
    test = d.role("test");

    demoSupport.reviewStep(options.PauseBetweenSteps,1,"PLS, an MLP and a 1-D CNN on 40 spectra", ...
        "PLS uses four latent variables. The MLP is a small network on five PCA scores; the CNN slides filters along the spectral axis. Both networks hold out 10% of the calibration beers to stop training early. Do the networks beat PLS on the test beers?");
    % @demo 1
    pls = fit(patworks.regression.PLS(NumComponents=4), cal);
    mlp = fit(patworks.Pipeline({patworks.decomposition.PCA(NumComponents=5), ...
        patworks.regression.MLP(HiddenLayerSizes=8, LearningRate=0.01, MaxEpochs=200, Backend="native")}), cal);
    cnn = fit(patworks.regression.CNN1D(MaxEpochs=60, Backend="native"), cal);
    names = ["PLS"; "MLP on PCA scores"; "CNN1D"];
    models = {pls; mlp; cnn};
    rmsep = zeros(3, 1);
    for k = 1:3
        rmsep(k) = patworks.metrics.rmse(test.Y, predict(models{k}, test));
    end
    errors = table(names, rmsep, 'VariableNames', ["Model", "RMSEP"]);
    predictedPlot = patworks.plot.predicted(pls, test, test, Predictions={[], predict(cnn, test)}, ...
        Names=["PLS", "CNN1D"], Title="Original extract of the test beers", Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps, errors);
    demoSupport.observe(options.PauseBetweenSteps, predictedPlot.Figure);

    demoSupport.reviewStep(options.PauseBetweenSteps,2,"How the CNN trained", ...
        "TrainingHistory records the mean training loss and the loss on the held-out beers after every epoch, on standardised responses. Training stops when the validation loss has not improved for Patience epochs, and the weights of the best epoch are kept.");
    % @demo 2
    history = cnn.TrainingHistory;
    historyFigure = demoSupport.newFigure("CNN training history", Visible=options.Visible);
    historyAxes = axes(historyFigure);
    plot(historyAxes, history.Epoch, history.TrainingLoss, history.Epoch, history.ValidationLoss);
    xline(historyAxes, cnn.BestEpoch, "--", "kept");
    xlabel(historyAxes, "Epoch");
    ylabel(historyAxes, "Mean squared error (standardised)");
    legend(historyAxes, ["training", "validation"]);
    title(historyAxes, "CNN1D: " + cnn.TerminationReason);
    % @end
    demoSupport.observe(options.PauseBetweenSteps, historyFigure);

    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Autoencoder reconstruction error as a novelty score", ...
        "An autoencoder compresses each spectrum to two latent values and decodes it again. Spectra unlike the calibration set reconstruct badly. We add a sloped baseline to the test beers and compare their errors with those of the unchanged test beers.");
    % @demo 3
    ae = fit(patworks.decomposition.Autoencoder(LatentDimension=2, MaxEpochs=100, ...
        LearningRate=0.005, ValidationFraction=0, Backend="native"), cal);
    baseline = 0.1 * linspace(0, 1, test.NumVariables);
    shifted = test.withX(test.X + baseline);
    normalError = reconstructionError(ae, test);
    shiftedError = reconstructionError(ae, shifted);
    noveltyFigure = demoSupport.newFigure("Autoencoder novelty", Visible=options.Visible);
    noveltyAxes = axes(noveltyFigure);
    semilogy(noveltyAxes, 1:test.NumSamples, normalError, "o", 1:test.NumSamples, shiftedError, "s");
    yline(noveltyAxes, max(ae.CalibrationError), ":", "largest calibration error");
    xlabel(noveltyAxes, "Test beer");
    ylabel(noveltyAxes, "Reconstruction error");
    legend(noveltyAxes, ["test beers", "with added baseline"], Location="best");
    % @end
    demoSupport.observe(options.PauseBetweenSteps, noveltyFigure);

    demoSupport.reviewStep(options.PauseBetweenSteps,4,"The same novelty score from a convolutional autoencoder", ...
        "ConvAutoencoder encodes with filters that slide along the spectral axis and pooling, as CNN1D does, and decodes by resizing and convolving back to the spectrum. It is meant for hundreds of spectra whose bands move or change shape; 40 beers and 30 epochs only show the calls. The errors of each model are in its own scaled units, so compare the two beer sets within a row. Does the added baseline raise the error of this model too, and how much of the spectrum does its reconstruction follow?");
    % @demo 4
    cae = fit(patworks.decomposition.ConvAutoencoder(LatentDimension=2, MaxEpochs=30, ...
        ValidationFraction=0, Backend="native"), cal);
    convError = reconstructionError(cae, test);
    convShiftedError = reconstructionError(cae, shifted);
    novelty = table(["Autoencoder"; "ConvAutoencoder"], [median(normalError); median(convError)], ...
        [median(shiftedError); median(convShiftedError)], ...
        'VariableNames', ["Model", "MedianTestError", "MedianErrorWithBaseline"]);
    reconstructionFigure = demoSupport.newFigure("ConvAutoencoder reconstruction", Visible=options.Visible);
    reconstructionAxes = axes(reconstructionFigure);
    plot(reconstructionAxes, test.Axis, [test.X(1, :); reconstruct(cae, test.X(1, :))].');
    xlabel(reconstructionAxes, "Wavelength (nm)");
    ylabel(reconstructionAxes, "Absorbance");
    legend(reconstructionAxes, ["test beer 1", "its reconstruction"], Location="best");
    title(reconstructionAxes, sprintf("ConvAutoencoder after %d epochs", cae.NumEpochsTrained));
    % @end
    demoSupport.observe(options.PauseBetweenSteps, novelty);
    demoSupport.observe(options.PauseBetweenSteps, reconstructionFigure);

    metrics = struct('PLSRMSEP', rmsep(1), 'MLPRMSEP', rmsep(2), 'CNNRMSEP', rmsep(3), ...
        'CNNEpochs', cnn.NumEpochsTrained, 'CNNBestEpoch', cnn.BestEpoch, ...
        'MedianTestError', median(normalError), 'MedianShiftedError', median(shiftedError), ...
        'ConvMedianTestError', median(convError), 'ConvMedianShiftedError', median(convShiftedError));
    figures = [predictedPlot.Figure historyFigure noveltyFigure reconstructionFigure];
    result = demoSupport.result(mfilename, figures, metrics, ...
        'Beer extract (% Plato); RMSEP on the 20 test beers. Networks need far more than 40 spectra.');
end
