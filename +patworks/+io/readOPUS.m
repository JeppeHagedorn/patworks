function result=readOPUS(files,options)
    %readOPUS - Read named Bruker OPUS one-dimensional data blocks natively
    %   R = readOPUS(FILES) reads one filename or a vector of filenames into
    %   R.X (files by variables). Automatic priority favors result spectra
    %   over intermediate spectra; full priority is in docs/DATA.md (Import from files).
    %   Within a type it selects the last named block: originals precede
    %   modified blocks, with directory order preserved in each group.
    %
    %   R = readOPUS(...,Block="a_2") selects an exact named block. Names
    %   include a, t, r, ph, scsm, scrf, igsm, igrf and suffixes _2, _3, ...
    %   R.Metadata.AvailableBlocks lists all supported names per file.
    %   Automatic selection must resolve the same name across every file.
    %
    %   R = readOPUS(...,SingleChannel="sample") restricts single-channel
    %   spectra and interferograms to sample blocks. "reference" selects
    %   reference blocks; "any" (default) allows either. MaxBytes limits
    %   cumulative input bytes (default 1 GiB); doubles need extra memory.
    %
    %   Data-status parameters define point format, scale and linear axis.
    %   Float32 and int32 point formats are supported. Series and compact
    %   files are rejected; unsupported auxiliary data are listed separately.
    %   Output includes decoded parameter sections, original timestamps
    %   and file SHA256 without PLS_Toolbox or DataSet objects.
    %
    %   See also patworks.io.readSPC, patworks.io.importSpectra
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
