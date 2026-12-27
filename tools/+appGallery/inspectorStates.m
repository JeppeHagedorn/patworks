function states = inspectorStates()
    %inspectorStates - Gallery states of the classic inspectors (figure windows)
    %   STATES = appGallery.inspectorStates() returns the gallery states of this
    %   window as a struct array of appGallery.entry elements; see
    %   appGalleryStates for the fields. One file per window, so that the
    %   builders of different windows do not edit the same file.
    %
    %   Example:
    %       states = appGallery.inspectorStates();
    %       disp([states.Name].')
    %
    %   See also appGalleryStates, appGallery.entry

    states = [ ...
        appGallery.entry("inspect-pls-beer", ...
            "Classic inspector: patworks.inspect on a 4-component PLS model of beer (calibration and test), one figure per view.", ...
            "figures", @appGallery.beerData, @(data, ~) inspectPLS(data))
        appGallery.entry("preprocessing-inspector-beer", ...
            "Classic PreprocessingInspector on a fitted SNV, SavGol, PLS pipeline of beer: the figure-based counterpart of the app.", ...
            "figures", @appGallery.beerData, @(data, ~) inspectPreprocessing(data))
        ];
end

function inspector = inspectPLS(data)
    model = fit(patworks.regression.PLS(NumComponents=4), data.role("calibration"));
    inspector = patworks.inspect(model, data, Visible="off");
end

function inspector = inspectPreprocessing(data)
    cal = data.role("calibration");
    recipe = patworks.Pipeline({patworks.preprocessing.SNV(), ...
        patworks.preprocessing.SavGol(Window=11, PolyOrder=2), ...
        patworks.regression.PLS(NumComponents=4)});
    model = fit(recipe, cal);
    inspector = patworks.inspector.PreprocessingInspector(model, cal.X, cal.Y, Axis=data.Axis, ...
        Metadata=struct('XAxisUnits', data.AxisUnits, 'ResponseNames', data.ResponseNames, ...
        'ResponseUnits', data.ResponseUnits));
    inspect(inspector, Visible="off");
end
