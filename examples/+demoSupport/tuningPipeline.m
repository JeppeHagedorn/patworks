function pipeline = tuningPipeline(settings)
    %tuningPipeline - Build a fresh spectral preprocessing and PLS pipeline
    %   PIPELINE = tuningPipeline(SETTINGS) constructs every estimator anew.
    %   No fitted references or advancing augmentation streams are shared.
    %   Mean centering is learned after the candidate's preprocessing.
    %
    %   See also demoSupport.tuningCandidates, demoPipelineTuning
    arguments
        settings (1,1) {mustBeA(settings,'struct')}
    end
    prefix = demoSupport.tuningPreprocessor(settings);
    steps = prefix.Steps;
    steps{end+1} = patworks.regression.PLS(NumComponents=settings.Components,Scale=false);
    pipeline = patworks.Pipeline(steps);
end
