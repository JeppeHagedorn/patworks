function prefix = tuningPreprocessor(settings)
    %tuningPreprocessor - Build fresh preprocessing for component-path search
    %   PREFIX = tuningPreprocessor(SETTINGS) constructs scatter correction,
    %   smoothing and mean centering without a terminal prediction model.
    %   Seeded native VSN uses bounded settings for the small demos.
    %
    %   See also demoSupport.tuningPipeline, demoPipelineTuning
    arguments
        settings (1,1) {mustBeA(settings,'struct')}
    end
    steps = {};
    switch string(settings.Scatter)
        case "none"
        case "snv"
            steps{end+1} = patworks.preprocessing.SNV();
        case "emsc"
            steps{end+1} = patworks.preprocessing.EMSC(Order=2);
        case "vsn"
            steps{end+1} = patworks.preprocessing.VSN( ...
                NumParameters=2,ResidualTolerance=.05,NumIterations=40, ...
                NumCouples=10,Seed=2300);
        otherwise
            error('patworks:demos:UnknownScatter','Unknown candidate scatter method.');
    end
    switch string(settings.Smoothing)
        case "none"
        case "savgol"
            steps{end+1} = patworks.preprocessing.SavGol( ...
                Window=settings.Window,PolyOrder=2);
        case "whittaker"
            steps{end+1} = patworks.preprocessing.WhittakerFilter(Lambda=settings.Lambda);
        otherwise
            error('patworks:demos:UnknownSmoothing','Unknown candidate smoothing method.');
    end
    steps{end+1} = patworks.preprocessing.StandardScaler(WithStd=false);
    prefix = patworks.Pipeline(steps);
end
