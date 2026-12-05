classdef IntensityConverter < patworks.Transformer
    %IntensityConverter - Convert spectral intensity units
    %   OBJ = IntensityConverter creates absorbance-to-transmittance
    %   conversion. Ratios use fractions rather than percentages.
    %
    %   OBJ = IntensityConverter(InputUnit=A,OutputUnit=B) selects a pair:
    %   absorbance/transmittance, reflectance/kubelka_munk, or
    %   reflectance/pseudoabsorbance. Each pair supports both directions.
    %   Nonphysical inputs warn and retain NumPy's real floating-point
    %   behavior, including NaN or Inf. Values are not clipped.
    %
    %   IntensityConverter functions:
    %       fit          - Validate the requested pair and spectral width
    %       transform    - Convert intensities using the fitted pair
    %       fitTransform - Fit and convert calibration spectra
    %
    %   IntensityConverter properties:
    %       InputUnit     - Original intensity unit
    %       OutputUnit    - Converted intensity unit
    %       IsFitted      - Whether calibration has completed
    %       NumFeaturesIn - Number of input variables
    %
    %   See also patworks.Pipeline, RangeNormalizer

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
                error('patworks:physics:UnsupportedConversion', ...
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
        warning('patworks:physics:NonPhysicalInput', ...
            'Nonphysical %s inputs retain floating-point conversion behavior.',unit);
    end
end
