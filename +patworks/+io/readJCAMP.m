function [result,data]=readJCAMP(files,options)
    %readJCAMP - Read JCAMP-DX infrared, Raman and UV-Vis spectra
    %   R = patworks.io.readJCAMP(FILES) reads one or more JCAMP-DX files
    %   (.jdx, .dx, .jcamp) and stacks every spectrum as a row of R.X; a
    %   compound (LINK) file gives one row per spectral block.
    %   [R, D] = patworks.io.readJCAMP(FILES) also returns a
    %   patworks.SpectralData. Use it for instrument exports in the IUPAC
    %   JCAMP-DX format; use importSpectra for a single file of any format.
    %
    %   Inputs:
    %       FILES - file name or vector of file names; all spectra must share
    %               the same axis and units (no interpolation)
    %
    %   Options:
    %       PeakTables - "error" (default) or "skip": what to do with blocks
    %                    that hold a ##PEAK TABLE= instead of a spectrum
    %       MaxBytes   - limit on the total input file size (default 1 GiB)
    %
    %   Result (struct, as readSPC and readOPUS):
    %       X              - spectra, one row per spectral block
    %       Metadata       - XAxis, AxisLabel ("Wavenumber", "Raman shift",
    %                        "Wavelength", ...), XAxisUnits ("cm^-1", "nm",
    %                        ...), SampleIDs, SourceMetadata (every ##LABEL=
    %                        of each block)
    %       SampleMetadata - per row: Title, DataType, Block (position in the
    %                        file), YUnits, Encoding ("AFFN"/"ASDF"),
    %                        Timestamp (from ##LONG DATE=), DateRaw, File, ...
    %       Rows, Columns, ExcludedVariables, Source (with SHA256), Format
    %
    %   Notes:
    %       Reads ##XYDATA=(X++(Y..Y)) in AFFN and compressed ASDF form (SQZ,
    %       DIF with Y checks, DUP) and ##XYPOINTS=(XY..XY); applies ##XFACTOR=
    %       and ##YFACTOR=. ##NPOINTS=, ##FIRSTX=, ##LASTX= and the X value of
    %       every line are checked against the decoded data (JCAMPNPoints,
    %       JCAMPFirstX, JCAMPLastX, JCAMPXCheck); a failed Y check raises
    %       JCAMPYCheck. NTUPLES (NMR, MS) files are not supported. Written
    %       from McDonald & Wilks (1988) and Lampen et al. (1999).
    %
    %   Example:
    %       file = string(tempname) + ".jdx";   % write a small AFFN spectrum
    %       x = 4000:-100:1000; y = exp(-((x - 2500)/400).^2);
    %       records = ["##TITLE=Example"; "##JCAMP-DX=4.24"; "##DATA TYPE=INFRARED SPECTRUM"; ...
    %           "##XUNITS=1/CM"; "##YUNITS=ABSORBANCE"; "##XFACTOR=1"; "##YFACTOR=0.0001"; ...
    %           "##FIRSTX=4000"; "##LASTX=1000"; "##NPOINTS=31"; "##XYDATA=(X++(Y..Y))"];
    %       writelines([records; compose("%d %d", [x; round(y/1e-4)].'); "##END="], file);
    %       [r, d] = patworks.io.readJCAMP(file);
    %       patworks.plot.spectra(d);
    %       delete(file);
    %
    %   See also importSpectra, readSPC, readOPUS, readTable, patworks.SpectralData
    arguments
        files
        options.PeakTables {mustBeTextScalar,mustBeMember(options.PeakTables,["error","skip"])}="error"
        options.MaxBytes (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive}=1073741824
    end
    peakTables=string(options.PeakTables);
    parser=@(bytes)patworks.io.internal.jcampParse(bytes,peakTables);
    result=patworks.io.internal.instrumentRead(files,double(options.MaxBytes),parser,"jcamp");
    if nargout>1
        data=patworks.io.internal.spectralData(result);
    end
end
