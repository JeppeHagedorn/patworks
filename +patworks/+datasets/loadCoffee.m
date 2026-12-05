function [X,Y,info] = loadCoffee(options)
    %loadCoffee - Load the upstream coffee spectra and origin labels
    %   X = loadCoffee returns a table of 60 spectra with 1841 variables.
    %
    %   [X,Y] = loadCoffee also returns the table of coffee origin labels.
    %
    %   [X,Y,INFO] = loadCoffee also returns axis and provenance metadata.
    %
    %   [...] = loadCoffee(Output=FORMAT) selects "table" (default),
    %   or "matrix". Matrix output returns labels as strings. The retired
    %   "dataset" output raises patworks:NativeOnly.
    %
    %   See also loadFermentationTrain, loadFermentationTest
    arguments
        options.Output {mustBeTextScalar,mustBeMember(options.Output,["table","matrix","dataset"])} = "table"
    end
    [X,Y,info] = patworks.datasets.internal.loadData("coffee",string(options.Output));
end
