function [value,backend]=handoffFileHash(file,options)
    %handoffFileHash - Fingerprint a local file with streaming SHA256
    %   VALUE = handoffFileHash(FILE) returns a lowercase hexadecimal string
    %   without decoding file contents. Windows uses supported .NET when
    %   available; Java is optional and a portable MATLAB fallback is built
    %   in. The file is streamed without loading it completely into memory.
    %
    %   [VALUE,BACKEND] = handoffFileHash(...) reports the implementation
    %   used. Path, RNG and .NET configuration are unchanged.
    %
    %   VALUE = handoffFileHash(...,Backend=B) selects an internal testing
    %   backend: "auto" (default), "dotnet", "java" or "matlab". Automatic
    %   selection falls back when a runtime is unavailable, including on
    %   workers. Explicit unavailable backends raise a dedicated error.
    %
    %   See also patworks.io.importSpectra, usejava
    arguments
        file {mustBeTextScalar}
        options.Backend {mustBeTextScalar,mustBeMember(options.Backend,["auto","dotnet","java","matlab"])}="auto"
    end
    % Retain the established missing/unreadable-file error on every backend.
    descriptor=fopen(file,'rb');
    if descriptor<0, error('patworks:integration:FileRead','Cannot read %s.',file); end
    fclose(descriptor);
    requested=string(options.Backend);
    if requested=="dotnet" || requested=="auto" && ispc
        try
            value=dotnetHash(file);backend="dotnet";return
        catch problem
            if requested=="dotnet",unavailable("dotnet",problem);end
        end
    end
    if requested=="java" || requested=="auto" && usejava('jvm')
        try
            if ~usejava('jvm'),error('patworks:integration:NoJVM','Java is unavailable.');end
            value=javaHash(file);backend="java";return
        catch problem
            if requested=="java",unavailable("java",problem);end
        end
    end
    value=patworks.internal.sha256File(file);backend="matlab";
end
function value=dotnetHash(file)
    stream=System.IO.File.OpenRead(char(file));
    streamCleanup=onCleanup(@()stream.Dispose());
    algorithm=System.Security.Cryptography.SHA256.Create();
    algorithmCleanup=onCleanup(@()algorithm.Dispose());
    bytes=uint8(algorithm.ComputeHash(stream));
    value=string(lower(reshape(dec2hex(bytes(:),2).',1,[])));
    clear algorithmCleanup streamCleanup
end
function value=javaHash(file)
    descriptor=fopen(file,'rb');
    if descriptor<0,error('patworks:integration:FileRead','Cannot read %s.',file);end
    cleanup=onCleanup(@()fclose(descriptor));
    digest=java.security.MessageDigest.getInstance('SHA-256');
    while true
        bytes=fread(descriptor,1048576,'*uint8');
        if isempty(bytes), break; end
        digest.update(typecast(bytes,'int8'));
    end
    [message,number]=ferror(descriptor);
    if number~=0 && ~feof(descriptor),error('patworks:integration:FileRead','Cannot read %s: %s',file,message);end
    value=string(lower(reshape(dec2hex(typecast(digest.digest(),'uint8'),2).',1,[])));
    clear cleanup
end
function unavailable(backend,cause)
    problem=MException('patworks:integration:HashBackendUnavailable', ...
        'The requested %s SHA256 backend is unavailable. Use Backend="auto" or "matlab".',backend);
    throw(addCause(problem,cause));
end
