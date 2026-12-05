function result = demoMultiBlockExpansion(options)
    %demoMultiBlockExpansion - Align and fuse two spectral instruments
    %   RESULT = demoMultiBlockExpansion learns independent block centering
    %   and scaling, aligns deliberately reversed Raman sample IDs and
    %   predicts untouched samples using a fitted multiblock PLS model.
    %
    %   RESULT = demoMultiBlockExpansion(Visible="off") hides figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.regression.MultiBlockRegressor
    arguments
        options.Visible {mustBeTextScalar,mustBeMember(options.Visible,["on","off"])} = "on"
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Align and fuse two spectral instruments", ...
        "Compare the first NIR and Raman specimen IDs. What would joining the two instruments by row number do to the calibration?");
    stream = RandStream('mt19937ar','Seed',2300);
    t = linspace(-1,1,80).';
    factors = [t,sin(3*t),cos(5*t)];
    nirAxis = linspace(900,1700,250);
    ramanAxis = linspace(200,1800,180);
    nirBasis = exp(-((nirAxis-[1050;1250;1500])./[40;75;50]).^2);
    ramanBasis = exp(-((ramanAxis-[400;900;1400])./[80;55;100]).^2);
    nir = factors*nirBasis+.008*randn(stream,80,250)+3;
    raman = factors*ramanBasis+.008*randn(stream,80,180)+8;
    y = [factors(:,1)+.3*factors(:,2),factors(:,3)-.2*factors(:,2)];
    % @demo 1
    ids = "sample-"+string((1:80).');
    train = mod((1:80).',4)~=0; test = ~train;
    blocks.nir = struct('Data',nir(train,:),'SampleIDs',ids(train));
    blocks.raman = struct('Data',flipud(raman(train,:)),'SampleIDs',flipud(ids(train)));
    external.nir = struct('Data',nir(test,:),'SampleIDs',ids(test));
    external.raman = struct('Data',flipud(raman(test,:)),'SampleIDs',flipud(ids(test)));
    % @end
    demoSupport.observe(options.PauseBetweenSteps, ...
        table(blocks.nir.SampleIDs(1:5),blocks.raman.SampleIDs(1:5),VariableNames=["NIRRowID","RamanRowID"]));
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Reveal the fused model on independent specimens", ...
        "Inspect both instrument blocks and response-wise holdout predictions after the training-only scaling.");
    % @demo 2
    template = patworks.regression.MultiBlockRegressor( ...
        Estimator=patworks.regression.PLS(NumComponents=3,Scale=false), ...
        BlockScaling='unit-variance');
    fitted = template.fit(blocks,y(train,:),SampleIDs=ids(train));
    [prediction,predictionIDs] = fitted.predict(external);
    assert(isequal(predictionIDs,ids(test)),'patworks:demos:IDOrder', ...
        'Predictions must retain the first block sample order.');
    % @end
    % Both instrument blocks of the independent specimens, coloured by response 1.
    responses = ["Response 1","Response 2"];
    nirTest = patworks.SpectralData(nir(test,:),Axis=nirAxis,AxisName="Wavelength",AxisUnits="nm", ...
        Y=y(test,:),ResponseNames=responses,Name="NIR test");
    ramanTest = patworks.SpectralData(raman(test,:),Axis=ramanAxis,AxisName="Raman shift",AxisUnits="cm⁻¹", ...
        Y=y(test,:),ResponseNames=responses,Name="Raman test");
    nirPlot = patworks.plot.spectra(nirTest,ColorBy="Response 1",YLabel="Signal (a.u.)", ...
        Title="NIR block",Visible=options.Visible);
    ramanPlot = patworks.plot.spectra(ramanTest,ColorBy="Response 1",YLabel="Signal (a.u.)", ...
        Title="Raman block: IDs aligned before fusion",Visible=options.Visible);

    % Predictions of both responses side by side. MultiBlockRegressor takes a
    % struct of blocks, not one SpectralData, so patworks.plot.predicted cannot
    % predict it; the plotting engine draws the predictions instead.
    predictionFigure = demoSupport.newFigure('Fused model on independent specimens',Visible=options.Visible);
    layout = tiledlayout(predictionFigure,1,2,'TileSpacing','compact','Padding','compact');
    for response = 1:2
        responseView = patworks.plotting.PredictedVsActualPlot(y(test,response),prediction(:,response), ...
            Label="Independent test");
        responseView.render(nexttile(layout),Title=responses(response)+": fitted joined model", ...
            XLabel="Reference "+responses(response),YLabel="Predicted "+responses(response));
    end

    metrics = struct('CalibrationSamples',nnz(train),'TestSamples',nnz(test), ...
        'BlockWidths',fitted.BlockWidths,'CalibrationBlockScales',fitted.BlockScale, ...
        'SampleAlignmentVerified',true,'TestRMSE',sqrt(mean((prediction-y(test,:)).^2,1)));
    result = demoSupport.result(mfilename,[nirPlot.Figure,ramanPlot.Figure,predictionFigure],metrics, ...
        'Instrument blocks keep their own variables and axes. Explicit IDs align reversed Raman rows; training-only block centering and variance weights are reused for new samples.');
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
