function prefix=beerRecipe(settings)
    %beerRecipe - Create one unfitted preprocessing lesson recipe
    %   PREFIX = beerRecipe(SETTINGS) creates SG smoothing and centering,
    %   optionally preceded by SNV when SETTINGS.Recipe is "SNV+SG".
    %
    %   See also patworks.Pipeline, patworks.modelSelection.plsPathSearch
    steps = {patworks.preprocessing.SavGol(Window=11,PolyOrder=2), ...
        patworks.preprocessing.StandardScaler(WithStd=false)};
    if string(settings.Recipe)=="SNV+SG"
        steps = [{patworks.preprocessing.SNV()},steps];
    end
    prefix = patworks.Pipeline(steps);
end
