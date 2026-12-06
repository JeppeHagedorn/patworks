function [X,Y,info] = loadFermentationTest(options)
    %loadFermentationTest - Load online fermentation spectra and HPLC reference data
    %   X = patworks.datasets.loadFermentationTest returns a 1629-by-1047 table
    %   of spectra recorded during one fermentation (example data of the
    %   chemotools project). [X,Y] = ... also returns 34 HPLC samples: time
    %   and five analytes (glucose, xylose, acetic acid, ethanol, furfural),
    %   and [X,Y,INFO] adds the axis (INFO.Axis) and provenance. Use it as an
    %   independent test run for a model calibrated with loadFermentationTrain.
    %
    %   Options:
    %       Output - "table" (default) or "matrix" (numeric X and Y).
    %                "dataset" is retired and errors with patworks:datasets:NativeOnly.
    %
    %   Notes:
    %       The HPLC samples were taken at other times than the spectra, so Y
    %       is not paired row by row with X (INFO.ResponseAligned is false);
    %       match them by time.
    %
    %   Example:
    %       [X, Y, info] = patworks.datasets.loadFermentationTest(Output="matrix");
    %       disp(size(Y))
    %       patworks.plot.spectra(X(1:100:end, :), Axis=info.Axis);
    %
    %   See also patworks.datasets.loadFermentationTrain, patworks.datasets.loadCoffee
    arguments
        options.Output {mustBeTextScalar,mustBeMember(options.Output,["table","matrix","dataset"])} = "table"
    end
    [X,Y,info] = patworks.datasets.internal.loadData("test",string(options.Output));
end
