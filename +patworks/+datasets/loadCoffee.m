function [X,Y,info] = loadCoffee(options)
    %loadCoffee - Load the coffee spectra and their origin labels
    %   X = patworks.datasets.loadCoffee returns a 60-by-1841 table of spectra
    %   (example data of the chemotools project; column names are the
    %   variable positions). [X,Y] = loadCoffee(...) also returns the country
    %   of origin of each spectrum (table with variable "labels") and
    %   [X,Y,INFO] adds the axis (INFO.Axis) and source provenance. Use it for
    %   classification examples; for regression studies use
    %   patworks.datasets.load.
    %
    %   Options:
    %       Output - "table" (default) or "matrix" (numeric X, string labels Y).
    %                "dataset" is retired and errors with patworks:datasets:NativeOnly.
    %
    %   Example:
    %       [X, Y, info] = patworks.datasets.loadCoffee(Output="matrix");
    %       disp(unique(Y).')
    %       patworks.plot.spectra(X, Axis=info.Axis);
    %
    %   See also patworks.datasets.load, patworks.datasets.loadFermentationTrain
    arguments
        options.Output {mustBeTextScalar,mustBeMember(options.Output,["table","matrix","dataset"])} = "table"
    end
    [X,Y,info] = patworks.datasets.internal.loadData("coffee",string(options.Output));
end
