function data = makeSpectra(options)
    %makeSpectra - Generate reproducible paired spectral demonstration data
    %   DATA = makeSpectra returns 24 calibration and eight test spectra
    %   with 512 wavelength variables. Replicate sample groups stay together.
    %
    %   DATA = makeSpectra(NumVariables=P,NumSamples=N,Seed=S) changes the
    %   fixture size and local seed. N is a multiple of eight, at least 16.
    %   The caller's global random stream is unchanged.
    %
    %   DATA.Cal and DATA.Test contain baseline-free Clean spectra, Noisy,
    %   Scatter, Baseline, Interference, Spikes, Observed, Primary and Secondary
    %   variants. FirstDerivative and SecondDerivative use wavelength units.
    %   Axis, DeltaX, responses y, Groups and FoldIDs accompany the spectra.
    %   Cal.FoldIDs defines three grouped folds; reserved test IDs are zero.
    %
    %   See also demoSNV, demoSavGolDerivative
    arguments
        options.NumVariables (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeGreaterThanOrEqual(options.NumVariables,64)} = 512
        options.NumSamples (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeGreaterThanOrEqual(options.NumSamples,16)} = 32
        options.Seed (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative,mustBeLessThanOrEqual(options.Seed,4294967295)} = 2300
    end
    if mod(options.NumSamples,8)~=0
        error('patworks:demos:SampleCount','NumSamples must be a multiple of eight.');
    end
    n = double(options.NumSamples);
    p = double(options.NumVariables);
    stream = RandStream('mt19937ar','Seed',double(options.Seed));
    axis = linspace(900,1700,p);
    coordinate = (axis-1300)/400;
    groups = repelem((1:n/2).',2);
    a = repelem(0.4+0.9*rand(stream,n/2,1),2);
    b = repelem(0.3+0.6*rand(stream,n/2,1),2);
    centers = [1110 1370 1530];
    widths = [38 55 22];
    peaks = exp(-((axis-centers.')./widths.').^2);
    first = -2*(axis-centers.')./(widths.'.^2).*peaks;
    second = (4*(axis-centers.').^2./(widths.'.^4)-2./(widths.'.^2)).*peaks;
    coefficients = [a b repmat(.16,n,1)];
    all.Clean = coefficients*peaks;
    all.FirstDerivative = coefficients*first;
    all.SecondDerivative = coefficients*second;
    all.Noise = .008*randn(stream,n,p);
    all.Noisy = all.Clean+all.Noise;
    all.Scale = .75+.5*rand(stream,n,1);
    all.Offset = .1+.04*randn(stream,n,1);
    all.BaselineTerm = .18+.04*rand(stream,n,1) ...
        +.04*randn(stream,n,1).*coordinate ...
        +(.08+.02*rand(stream,n,1)).*coordinate.^2;
    interferent = exp(-((axis-1235)/45).^2);
    contamination = .35*rand(stream,n,1).*interferent;
    all.Scatter = all.Scale.*all.Clean+all.Offset+all.Noise;
    all.Baseline = all.Clean+all.BaselineTerm+all.Noise;
    all.Interference = all.Clean+contamination+all.Noise;
    all.Observed = all.Scale.*all.Clean+all.BaselineTerm+contamination+all.Noise;
    all.Spikes = all.Noisy;
    for row=1:n
        locations = randi(stream,[8 p-8],1,3);
        all.Spikes(row,locations) = all.Spikes(row,locations)+[.2 -.15 .25];
    end
    all.Primary = all.Clean+.004*randn(stream,n,p);
    all.Secondary = 1.12*all.Clean+.06+.025*coordinate+.004*randn(stream,n,p);
    all.Target = all.Secondary;
    all.y = a+.005*randn(stream,n,1);
    all.Groups = groups;
    all.FoldIDs = zeros(n,1);
    testRows = mod(groups,4)==0;
    calGroups = unique(groups(~testRows),'stable');
    for index=1:numel(calGroups)
        all.FoldIDs(groups==calGroups(index)) = mod(index-1,3)+1;
    end
    data = struct('Axis',axis,'DeltaX',axis(2)-axis(1), ...
        'InterferenceSpectrum',interferent,'Seed',double(options.Seed));
    names = fieldnames(all);
    for index=1:numel(names)
        data.Cal.(names{index}) = all.(names{index})(~testRows,:);
        data.Test.(names{index}) = all.(names{index})(testRows,:);
    end
    data.External = linspace(.02,.2,8).'*interferent ...
        +linspace(-.02,.02,8).'*coordinate;
    data.ExternalSampleIDs = repelem((1:4).',2);
end
