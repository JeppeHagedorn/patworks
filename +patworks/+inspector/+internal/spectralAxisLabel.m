function text = spectralAxisLabel(units)
    %spectralAxisLabel - Plot label of a spectral axis from its units
    %   TEXT = spectralAxisLabel(UNITS) returns "Wavelength (nm)" for a unit
    %   of length, "Wavenumber (cm⁻¹)" for reciprocal centimetres and
    %   "Axis value (UNITS)" for any other unit, whose quantity it does not
    %   guess. UNITS that already name the quantity, such as "Raman shift
    %   (cm-1)", are returned as they are. Without units TEXT is "", and the
    %   caller keeps its own default.
    text = "";
    units = strtrim(string(units));
    if ~isscalar(units) || ismissing(units) || strlength(units) == 0
        return
    end
    lengths = ["nm" "um" "µm" "μm" "mm" "å" "nanometer" "nanometers" "nanometre" ...
        "nanometres" "micrometer" "micrometers" "micrometre" "micrometres" ...
        "micron" "microns" "angstrom" "angstroms"];
    if contains(units,"(")
        text = units;
    elseif contains(units,"cm",IgnoreCase=true) && contains(units,["-1" "⁻¹" "1/"])
        text = "Wavenumber (cm⁻¹)";
    elseif ismember(lower(units),lengths)
        text = "Wavelength ("+units+")";
    else
        text = "Axis value ("+units+")";
    end
end
