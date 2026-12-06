function result=readOPUS(files,options)
    %readOPUS - Read spectra from Bruker OPUS files
    %   R = patworks.io.readOPUS(FILES, Block=B) reads one named data block
    %   (for example absorbance "a") from each OPUS file and stacks them as
    %   rows of R.X. Use it for Bruker .0, .1, ... or .opus files; use
    %   importSpectra for a single file of any format. Wrap the result in
    %   patworks.SpectralData yourself (see docs/DATA.md).
    %
    %   Inputs:
    %       FILES - file name or vector of file names; all must share the
    %               same axis and units (no interpolation)
    %
    %   Options:
    %       Block         - block name: "a", "t", "r", "ph", "scsm", "scrf",
    %                       "igsm", "igrf", ...; "_2", "_3" for repeated blocks.
    %                       Default "" picks by priority (result spectra first;
    %                       the last block of a family, so a processed "a_2"
    %                       wins over "a"); docs/DATA.md lists the order
    %       SingleChannel - "any" (default), "sample" or "reference": which
    %                       single-channel and interferogram blocks may be used
    %       MaxBytes      - limit on the total input file size (default 1 GiB)
    %
    %   Result (struct):
    %       X              - one spectrum per file
    %       Metadata       - XAxis, AxisLabel, XAxisUnits, SampleIDs,
    %                        AvailableBlocks, Blocks, Parameters,
    %                        UnsupportedBlocks
    %       SampleMetadata - per row: File, Block, Timestamp, DateRaw, TimeRaw
    %       Rows, Columns, ExcludedVariables, Source (with SHA256), Format
    %
    %   Notes:
    %       Automatic selection must resolve to the same block name in every
    %       file (otherwise BlockMismatch: set Block). Float32 and int32 data
    %       only; series and compact files are rejected. Timestamps are
    %       unzoned wall-clock times.
    %
    %   Example:
    %       file = string(tempname) + ".0";   % write a one-block absorbance file
    %       x = linspace(4000, 1000, 61); type = 2^30 + 4096 + 15;
    %       fid = fopen(file, "w", "ieee-le");
    %       fwrite(fid, [10 10 254 254], "uint8"); fwrite(fid, 920622, "double"); fwrite(fid, [24 2 2], "uint32");
    %       fwrite(fid, [type 61 48, type+16 23 292], "uint32");   % directory: data, status
    %       fwrite(fid, exp(-((x - 2500)/300).^2), "single");
    %       fwrite(fid, ['NPT' 0], "uint8"); fwrite(fid, [0 2], "uint16"); fwrite(fid, 61, "int32");
    %       fwrite(fid, ['DPF' 0], "uint8"); fwrite(fid, [0 2], "uint16"); fwrite(fid, 1, "int32");
    %       fwrite(fid, ['CSF' 0], "uint8"); fwrite(fid, [1 4], "uint16"); fwrite(fid, 1, "double");
    %       fwrite(fid, ['FXV' 0], "uint8"); fwrite(fid, [1 4], "uint16"); fwrite(fid, x(1), "double");
    %       fwrite(fid, ['LXV' 0], "uint8"); fwrite(fid, [1 4], "uint16"); fwrite(fid, x(end), "double");
    %       fwrite(fid, ['DXU' 0], "uint8"); fwrite(fid, [2 2], "uint16"); fwrite(fid, ['WN' 0 0], "uint8");
    %       fwrite(fid, ['END' 0 0 0 0 0], "uint8"); fclose(fid);
    %       r = patworks.io.readOPUS(file, Block="a");
    %       r.Metadata.AvailableBlocks
    %       delete(file);
    %
    %   See also importSpectra, readSPC, patworks.SpectralData
    arguments
        files
        options.Block {mustBeTextScalar}=""
        options.SingleChannel {mustBeTextScalar,mustBeMember(options.SingleChannel,["any","sample","reference"])}="any"
        options.MaxBytes (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive}=1073741824
    end
    block=lower(string(options.Block));channel=string(options.SingleChannel);
    if ismissing(block),error('patworks:io:OPUSBlock','Block cannot be missing text.');end
    parser=@(bytes)patworks.io.internal.opusParse(bytes,block,channel);
    result=patworks.io.internal.instrumentRead(files,double(options.MaxBytes),parser,"opus");
end
