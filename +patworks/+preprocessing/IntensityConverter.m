classdef IntensityConverter < patworks.Transformer
    %IntensityConverter - Convert between absorbance, transmittance and reflectance units
    %   OBJ = patworks.preprocessing.IntensityConverter(InputUnit=A, OutputUnit=B)
    %   converts every value; both directions of each pair are supported:
    %       absorbance <-> transmittance      T = 10^-A
    %       reflectance <-> pseudoabsorbance  A = log10(1/R)
    %       reflectance <-> kubelka_munk      F = (1-R)^2/(2R)
    %   Transmittance and reflectance are fractions (0 to 1), not percent.
    %   Use it to bring spectra to a scale where the signal is linear in
    %   concentration (absorbance or Kubelka-Munk) before modelling. Nothing is
    %   learned from the data; fit only checks that the pair is supported.
    %
    %   Options:
    %       InputUnit  - "absorbance" (default), "transmittance", "reflectance",
    %                    "kubelka_munk" or "pseudoabsorbance"
    %       OutputUnit - "transmittance" (default) or another unit of a pair above
    %
    %   Notes:
    %       Nothing is clipped. Out-of-range input is handled per direction:
    %       - absorbance to transmittance (and pseudoabsorbance to
    %         reflectance): no check; a negative A gives T > 1.
    %       - transmittance to absorbance (and reflectance to
    %         pseudoabsorbance): any value <= 0 warns
    %         (patworks:preprocessing:NonPhysicalInput); 0 gives Inf and a
    %         negative value NaN. Values above 1 give negative absorbance
    %         without a warning.
    %       - reflectance to kubelka_munk: any R <= 0 warns; R = 0 gives Inf
    %         and a negative R a finite negative F. R above 1 is not flagged.
    %       - kubelka_munk to reflectance: any F < 0 warns; -2 < F < 0
    %         gives NaN, F <= -2 a finite value.
    %
    %   References:
    %       Kubelka, P. and Munk, F. (1931). Ein Beitrag zur Optik der
    %         Farbanstriche. Z. Tech. Phys. 12, 593-601.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       fitted = fit(patworks.preprocessing.IntensityConverter(OutputUnit="transmittance"), cal);
    %       patworks.plot.spectra(transform(fitted, cal), YLabel="Transmittance");
    %
    %   See also NonNegativeClip, patworks.Pipeline

    properties (SetAccess = private)
        InputUnit = "absorbance"
        OutputUnit = "transmittance"
    end

    methods
        function obj = IntensityConverter(options)
            arguments
                options.InputUnit {mustBeTextScalar,mustBeMember(options.InputUnit,["absorbance","transmittance","reflectance","kubelka_munk","pseudoabsorbance"])} = "absorbance"
                options.OutputUnit {mustBeTextScalar,mustBeMember(options.OutputUnit,["absorbance","transmittance","reflectance","kubelka_munk","pseudoabsorbance"])} = "transmittance"
            end
            obj.InputUnit = string(options.InputUnit);
            obj.OutputUnit = string(options.OutputUnit);
        end
    end

    methods (Access = protected)
        function obj = fitCore(obj, ~)
            pairs = ["absorbance>transmittance", "transmittance>absorbance", ...
                "reflectance>kubelka_munk", "kubelka_munk>reflectance", ...
                "reflectance>pseudoabsorbance", "pseudoabsorbance>reflectance"];
            if ~any(obj.InputUnit + ">" + obj.OutputUnit == pairs)
                error('patworks:preprocessing:UnsupportedConversion', ...
                    'Conversion from %s to %s is unsupported.',obj.InputUnit,obj.OutputUnit);
            end
        end

        function Y = transformCore(obj, X)
            pair = obj.InputUnit + ">" + obj.OutputUnit;
            switch pair
                case {"absorbance>transmittance","pseudoabsorbance>reflectance"}
                    Y = 10.^(-X);
                case {"transmittance>absorbance","reflectance>pseudoabsorbance"}
                    warnNonphysical(X <= 0,obj.InputUnit);
                    X(X < 0) = NaN;
                    Y = -log10(X);
                case "reflectance>kubelka_munk"
                    warnNonphysical(X <= 0,obj.InputUnit);
                    Y = (1-X).^2 ./ (2*X);
                case "kubelka_munk>reflectance"
                    warnNonphysical(X < 0,obj.InputUnit);
                    radicand = (1+X).^2-1;
                    radicand(radicand < 0) = NaN;
                    Y = (1+X)-sqrt(radicand);
            end
        end
    end
end

function warnNonphysical(mask,unit)
    if any(mask,'all')
        warning('patworks:preprocessing:NonPhysicalInput', ...
            'Nonphysical %s inputs retain floating-point conversion behavior.',unit);
    end
end
