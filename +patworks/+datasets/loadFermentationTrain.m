function [X,Y,info] = loadFermentationTrain(options)
    %loadFermentationTrain - Load synthetic fermentation calibration spectra and glucose
    %   X = patworks.datasets.loadFermentationTrain returns a 21-by-1047 table
    %   of synthetic spectra (example data of the chemotools project; column
    %   names are the axis values). [X,Y] = ... also returns the glucose
    %   reference, one row per spectrum, and [X,Y,INFO] adds the axis
    %   (INFO.Axis) and provenance. Use it with loadFermentationTest to
    %   calibrate on synthetic spectra and test on a real fermentation run.
    %
    %   Options:
    %       Output - "table" (default) or "matrix" (numeric X and Y).
    %                "dataset" is retired and errors with patworks:datasets:NativeOnly.
    %
    %   Example:
    %       [X, Y, info] = patworks.datasets.loadFermentationTrain(Output="matrix");
    %       patworks.plot.spectra(X, Axis=info.Axis, ColorBy=Y);
    %
    %   See also patworks.datasets.loadFermentationTest, patworks.datasets.loadCoffee
    arguments
        options.Output {mustBeTextScalar,mustBeMember(options.Output,["table","matrix","dataset"])} = "table"
    end
    [X,Y,info] = patworks.datasets.internal.loadData("train",string(options.Output));
end
