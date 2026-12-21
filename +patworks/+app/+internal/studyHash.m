function [value, backend] = studyHash(bytes, options)
    %studyHash - SHA-256 of a byte vector as lowercase hexadecimal text
    %   VALUE = patworks.app.internal.studyHash(BYTES) is the SHA-256 digest
    %   of the uint8 vector BYTES (empty: the digest of the empty message),
    %   as 64 lowercase hexadecimal characters. Like
    %   patworks.internal.handoffFileHash it uses .NET on Windows, then
    %   Java's MessageDigest where Java is available, and otherwise writes
    %   the bytes to a temporary file and hashes it with the portable
    %   patworks.internal.sha256File. Every backend gives the same digest,
    %   and automatic selection falls back silently when a runtime is
    %   unavailable (for example on a worker).
    %
    %   [VALUE,BACKEND] = studyHash(...) reports the implementation used.
    %
    %   VALUE = studyHash(...,Backend=B) selects an internal testing backend:
    %   "auto" (default), "dotnet", "java" or "matlab". An explicit backend
    %   that is unavailable raises patworks:io:HashBackendUnavailable.
    %
    %   See also patworks.app.internal.studyFingerprint,
    %       patworks.internal.handoffFileHash
    arguments
        bytes uint8
        options.Backend {mustBeTextScalar, mustBeMember(options.Backend, ["auto", "dotnet", "java", "matlab"])} = "auto"
    end
    bytes = reshape(bytes, [], 1);
    requested = string(options.Backend);
    if requested == "dotnet" || requested == "auto" && ispc
        try
            value = dotnetHash(bytes);
            backend = "dotnet";
            return
        catch problem
            if requested == "dotnet", unavailable("dotnet", problem); end
        end
    end
    if requested == "java" || requested == "auto" && usejava('jvm')
        try
            if ~usejava('jvm'), error('patworks:io:NoJVM', 'Java is unavailable.'); end
            value = javaHash(bytes);
            backend = "java";
            return
        catch problem
            if requested == "java", unavailable("java", problem); end
        end
    end
    value = portableHash(bytes);
    backend = "matlab";
end

function value = dotnetHash(bytes)
    % MATLAB passes a uint8 vector (either orientation) as a
    % one-dimensional System.Byte[]; an empty array does not convert, so
    % the empty message gets an explicit zero-length .NET array.
    buffer = bytes;
    if isempty(buffer)
        buffer = NET.createArray('System.Byte', 0);
    end
    algorithm = System.Security.Cryptography.SHA256.Create();
    algorithmCleanup = onCleanup(@() algorithm.Dispose());
    raw = uint8(algorithm.ComputeHash(buffer));
    value = string(lower(reshape(dec2hex(raw(:), 2).', 1, [])));
    clear algorithmCleanup
end

function value = javaHash(bytes)
    digest = java.security.MessageDigest.getInstance('SHA-256');
    if ~isempty(bytes)
        digest.update(typecast(bytes, 'int8'));
    end
    raw = typecast(digest.digest(), 'uint8');
    value = string(lower(reshape(dec2hex(raw(:), 2).', 1, [])));
end

function value = portableHash(bytes)
    file = string(tempname) + ".bin";
    descriptor = fopen(file, 'w');
    if descriptor < 0
        error('patworks:app:StudyWrite', 'Cannot write a temporary file to hash the data (%s).', file);
    end
    removeFile = onCleanup(@() deleteIfPresent(file));
    fwrite(descriptor, bytes, 'uint8');
    fclose(descriptor);
    value = patworks.internal.sha256File(file);
    clear removeFile
end

function unavailable(backend, cause)
    problem = MException('patworks:io:HashBackendUnavailable', ...
        'The requested %s SHA256 backend is unavailable. Use Backend="auto" or "matlab".', backend);
    throw(addCause(problem, cause));
end

function deleteIfPresent(file)
    if isfile(file)
        delete(file);
    end
end
