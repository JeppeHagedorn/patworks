function candidates = tuningCandidates(options)
    %tuningCandidates - Define a small set of spectral PLS candidates
    %   CANDIDATES = tuningCandidates returns illustrative combinations of
    %   scatter correction, smoothing and two/four-component PLS models.
    %
    %   CANDIDATES = tuningCandidates(IncludeVSN=true) adds native VSN with
    %   bounded deterministic fitting settings. This is a demonstration
    %   candidate list, not a recommended universal preprocessing search.
    %
    %   See also demoPipelineTuning, demoSupport.tuningPipeline
    arguments
        options.IncludeVSN (1,1) {mustBeA(options.IncludeVSN,'logical')} = false
    end
    prototype = struct('Scatter',"none",'Smoothing',"none", ...
        'Window',11,'Lambda',1e4,'Components',2);
    families = repmat(prototype,1,6);
    families(2).Smoothing = "savgol"; families(2).Window = 7;
    families(3).Scatter = "snv"; families(3).Smoothing = "savgol";
    families(4).Scatter = "emsc"; families(4).Smoothing = "savgol";
    families(5).Smoothing = "whittaker"; families(5).Lambda = 1e2;
    families(6).Smoothing = "whittaker"; families(6).Lambda = 1e4;
    if options.IncludeVSN
        families(end+1) = prototype;
        families(end).Scatter = "vsn"; families(end).Smoothing = "savgol";
    end
    candidates = repmat(prototype,1,2*numel(families));
    for index=1:numel(families)
        for componentIndex=1:2
            row = 2*(index-1)+componentIndex;
            candidates(row) = families(index);
            candidates(row).Components = 2*componentIndex;
        end
    end
end
