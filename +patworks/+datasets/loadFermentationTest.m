function [X,Y,info] = loadFermentationTest(options)
    %loadFermentationTest - Load online fermentation spectra and HPLC data
    %   X = loadFermentationTest returns 1629 spectra with 1047 variables.
    %
    %   [X,Y] = loadFermentationTest also returns 34 HPLC rows, including
    %   time and five analytes. These rows are measured at different times
    %   from the spectra and are not paired row-for-row.
    %
    %   [X,Y,INFO] = loadFermentationTest also returns axis/provenance data.
    %
    %   [...] = loadFermentationTest(Output=FORMAT) selects "table"
    %   (default) or "matrix". Matrix output returns numeric responses.
    %   The retired "dataset" output raises patworks:NativeOnly.
    %
    %   See also loadCoffee, loadFermentationTrain
    arguments
        options.Output {mustBeTextScalar,mustBeMember(options.Output,["table","matrix","dataset"])} = "table"
    end
    [X,Y,info] = patworks.datasets.internal.loadData("test",string(options.Output));
end
