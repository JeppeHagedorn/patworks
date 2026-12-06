function [X,Y,info] = loadData(kind,outputFormat)
    %loadData - Read the bundled upstream CSV data without changing headers
    if outputFormat=="dataset"
        error('patworks:datasets:NativeOnly', ...
            'DataSet output is retired. Select Output="table" or Output="matrix".');
    end
    dataFolder = fullfile(fileparts(fileparts(mfilename('fullpath'))),'data');
    switch kind
        case "coffee"
            spectraName = 'coffee_spectra.csv';
            responseName = 'coffee_labels.csv';
            titleText = 'Coffee origin';
        case "train"
            spectraName = 'train_spectra.csv';
            responseName = 'train_hplc.csv';
            titleText = 'Fermentation calibration';
        case "test"
            spectraName = 'fermentation_spectra.csv';
            responseName = 'fermentation_hplc.csv';
            titleText = 'Fermentation online test';
    end
    spectra = readtable(fullfile(dataFolder,spectraName),FileType="text", ...
        Delimiter=",",ReadVariableNames=true,VariableNamingRule="preserve",TextType="string");
    responses = readtable(fullfile(dataFolder,responseName),FileType="text", ...
        Delimiter=",",ReadVariableNames=true,VariableNamingRule="preserve",TextType="string");
    axisValues = str2double(string(spectra.Properties.VariableNames));
    assert(all(isfinite(axisValues)), 'patworks:datasets:InvalidAxis', ...
        'Bundled spectral headers must be numeric.');
    assert(isnumeric(spectra{:, :}) && ~isempty(spectra), ...
        'patworks:datasets:InvalidData','Bundled spectra must be numeric.');
    info = struct('Name',titleText,'Axis',axisValues, ...
        'ResponseNames',string(responses.Properties.VariableNames), ...
        'SpectraRowCount',height(spectra),'ResponseRowCount',height(responses), ...
        'ResponseAligned',height(spectra)==height(responses), ...
        'SourceCommit','d6e26c5bd5e652722e74d242021f8b327de34599', ...
        'SourceRepository','https://github.com/paucablop/chemotools', ...
        'SpectraFile',spectraName,'ResponseFile',responseName);
    X = spectra;
    Y = responses;
    if outputFormat ~= "table"
        X = spectra{:, :};
        Y = responses{:, :};
    end
end
