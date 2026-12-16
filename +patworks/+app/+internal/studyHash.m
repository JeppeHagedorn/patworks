function value = studyHash(bytes)
    %studyHash - SHA-256 of a byte vector as lowercase hexadecimal text
    %   VALUE = patworks.app.internal.studyHash(BYTES) is the SHA-256 digest
    %   of the uint8 vector BYTES (empty: the digest of the empty message),
    %   as 64 lowercase hexadecimal characters. It uses Java's
    %   MessageDigest when Java is available (as
    %   patworks.internal.handoffFileHash does) and otherwise writes the
    %   bytes to a temporary file and hashes it with the portable
    %   patworks.internal.sha256File; both give the same digest.
    %
    %   See also patworks.app.internal.studyFingerprint,
    %       patworks.internal.handoffFileHash
    arguments
        bytes uint8
    end
    bytes = reshape(bytes, [], 1);
    if usejava('jvm')
        try
            digest = java.security.MessageDigest.getInstance('SHA-256');
            if ~isempty(bytes)
                digest.update(typecast(bytes, 'int8'));
            end
            raw = typecast(digest.digest(), 'uint8');
            value = string(lower(reshape(dec2hex(raw, 2).', 1, [])));
            return
        catch
            % Java is there but cannot hash: the portable implementation below.
        end
    end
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

function deleteIfPresent(file)
    if isfile(file)
        delete(file);
    end
end
