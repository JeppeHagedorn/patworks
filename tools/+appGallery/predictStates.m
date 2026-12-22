function states = predictStates()
    %predictStates - Gallery states of the Predict app window
    %   STATES = appGallery.predictStates() returns the gallery states of
    %   this window as a struct array of appGallery.entry elements; see
    %   appGalleryStates for the fields. One file per window, so that the
    %   builders of different windows do not edit the same file.
    %
    %   Example:
    %       states = appGallery.predictStates();
    %       disp([states.Name].')
    %
    %   See also appGalleryStates, appGallery.entry

    states = [ ...
        appGallery.entry("predict-flagged", ...
            "Predict window on beer for a fitted PLS (SNV, 4 components): the 20 test rows, a test spectrum with a band at 1200 nm the calibration never had and one extrapolated past the highest calibration beer, with their reference values. Predictions by row with the calibration range as a blue band (coral dashed edges) and the flagged rows in coral; T² vs Q (log axes) of the calibration and new rows with the 95 % limits; the table with the reason of each flag; the perturbed spectrum marked (its reason in the sidebar); RMSEP, bias, SEP, RPDP (SD/RMSE) and the reference SD in the sidebar.", ...
            "app", @beerNew, @(inputs, position) flaggedState(inputs, position))
        appGallery.entry("predict-chart-time", ...
            "The same new rows over time (a datetime order, drawn in hours from the first sample) with the EWMA rule of ResidualControlChart on the residuals (target 0, spread of the calibration's CV residuals) at 99 % limits: the chart alarms count in the checks.", ...
            "app", @beerNew, @(inputs, position) chartState(inputs, position))
        appGallery.entry("predict-no-calibration", ...
            "Predict without Calibration= on a plain matrix: only the predictions; the T² vs Q tile says why it is empty, and the checks list what was skipped.", ...
            "app", @beerNew, @(inputs, position) bareState(inputs, position))
        ];
end

function inputs = beerNew()
    % The beer calibration, a fitted PLS with its CV, and the new rows.
    data = appGallery.beerData();
    cal = data.role("calibration");
    test = data.role("test");
    model = patworks.Pipeline({patworks.preprocessing.SNV(), patworks.regression.PLS(NumComponents=4)});
    splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=5);
    [~, high] = max(cal.Y);
    [~, low] = min(cal.Y);
    bump = 0.3 * exp(-((cal.Axis - 1200) / 15) .^ 2);
    X = [test.X; test.X(1, :) + bump; cal.X(high, :) + 1.5 * (cal.X(high, :) - cal.X(low, :))];
    samples = table(datetime(2026, 12, 1, 6, 0, 0) + minutes(20 * (0:size(X, 1) - 1)).', ...
        'VariableNames', {'Time'});
    newData = patworks.SpectralData(X, Axis=cal.Axis, AxisName=cal.AxisName, AxisUnits=cal.AxisUnits, ...
        SampleIDs=[string(test.SampleID); "perturbed"; "extrapolated"], Samples=samples, Name="beer new rows");
    inputs = struct('Calibration', cal, 'NewData', newData, 'Fitted', fit(model, cal), ...
        'CV', patworks.modelSelection.crossValidate(model, cal, cal.Y(:, 1), Splits=splits, ...
        Scoring="rmse", NJobs=1), 'Reference', [test.Y(:, 1); NaN; NaN]);
end

function app = flaggedState(inputs, position)
    app = patworks.app.Predict(inputs.Fitted, inputs.NewData, Calibration=inputs.Calibration, ...
        Reference=inputs.Reference, Order="row", Position=position, Visible="off");
    highlightSample(app, 21);
end

function app = chartState(inputs, position)
    app = patworks.app.Predict(inputs.Fitted, inputs.NewData, Calibration=inputs.Calibration, ...
        Reference=inputs.Reference, CV=inputs.CV, Chart="ewma", Confidence=0.99, ...
        Position=position, Visible="off");
end

function app = bareState(inputs, position)
    app = patworks.app.Predict(inputs.Fitted, inputs.NewData.X, Position=position, Visible="off");
end
