function [X,Y,info] = loadFermentationTrain(options)
    %loadFermentationTrain - Load synthetic fermentation calibration data
    %   X = loadFermentationTrain returns a table of 21 spectra with
    %   1047 variables. Column names preserve the original spectral axis.
    %
    %   [X,Y] = loadFermentationTrain also returns the glucose table.
    %
    %   [X,Y,INFO] = loadFermentationTrain also returns axis/provenance data.
    %
    %   [...] = loadFermentationTrain(Output=FORMAT) selects "table"
    %   (default) or "matrix". Matrix output returns numeric responses.
    %   The retired "dataset" output raises patworks:NativeOnly.
    %
    %   See also loadCoffee, loadFermentationTest
    arguments
        options.Output {mustBeTextScalar,mustBeMember(options.Output,["table","matrix","dataset"])} = "table"
    end
    [X,Y,info] = patworks.datasets.internal.loadData("train",string(options.Output));
end
