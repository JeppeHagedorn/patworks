function restoreSession(originalPath,stream,state)
    %restoreSession - Restore a Learn caller's path and random stream
    %   restoreSession(originalPath,STREAM,STATE) restores the supplied
    %   path, global RandStream handle and that stream's saved state.
    %
    %   See also path, RandStream, onCleanup
    path(originalPath);
    RandStream.setGlobalStream(stream);
    stream.State=state;
end
