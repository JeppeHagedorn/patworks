function result = demoNeuralNetworks(options)
    %demoNeuralNetworks - Neural networks against PLS on beer spectra, and autoencoder novelty
    %   RESULT = demoNeuralNetworks fits PLS, an MLP on PCA scores and a 1-D
    %   convolutional network (CNN1D) to the 40 beer calibration spectra
    %   and predicts the 20 test beers (step 1), shows the CNN's training
    %   and validation losses with the epoch early stopping kept (step 2),
    %   and trains an autoencoder whose reconstruction error separates
    %   test beers from test beers with an added baseline (step 3). With 40
    %   spectra PLS is the model to beat; the networks are trained on the
    %   native backend with small epoch counts so the demo runs in seconds.
    %
    %   RESULT = demoNeuralNetworks(Visible="off") hides figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.regression.MLP, patworks.regression.CNN1D,
    %       patworks.decomposition.Autoencoder, patworks.regression.PLS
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

    metrics = struct('PLSRMSEP', rmsep(1), 'MLPRMSEP', rmsep(2), 'CNNRMSEP', rmsep(3), ...
        'CNNEpochs', cnn.NumEpochsTrained, 'CNNBestEpoch', cnn.BestEpoch, ...
        'MedianTestError', median(normalError), 'MedianShiftedError', median(shiftedError));
    figures = [predictedPlot.Figure historyFigure noveltyFigure];
    result = demoSupport.result(mfilename, figures, metrics, ...
        'Beer extract (% Plato); RMSEP on the 20 test beers. Networks need far more than 40 spectra.');
end
