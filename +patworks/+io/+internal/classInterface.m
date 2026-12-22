function source = classInterface(source,classes,hasSchema,language)
    % Label text is encoded as UTF-8 bytes and never inserted as code.
    values = strings(numel(classes),1);
    args = "";
    sig = "";
    if hasSchema
        args = ", metadata";
        sig = ", Metadata metadata";
    end
    for j=1:numel(values)
        values(j) = string(sprintf('%02x',unicode2native(char(classes(j)),'UTF-8')));
    end
    data = join(""""+values+"""",","+newline+"        ");
    if language=="Python"
        source = source+join([
            ""
            "CLASS_NAMES = tuple(bytes.fromhex(s).decode('utf-8') for s in ["
            "        "+data+"])"
            ""
            "def classify(row"+args+"):"
            "    scores = decision(row"+args+")"
            "    return CLASS_NAMES[max(range(len(scores)), key=scores.__getitem__)]"
            ""],newline);
    else
        source = extractBefore(source,strlength(source)-1)+join([
            ""
            "    private static final String[] CLASS_HEX = {"
            "        "+data+"};"
            ""
            "    public static String className(int index) {"
            "        String s = CLASS_HEX[index];"
            "        byte[] bytes = new byte[s.length()/2];"
            "        for (int i=0; i<bytes.length; i++)"
            "            bytes[i] = (byte)Integer.parseInt(s.substring(2*i,2*i+2),16);"
            "        return new String(bytes,java.nio.charset.StandardCharsets.UTF_8);"
            "    }"
            ""
            "    public static String classify(double[] row"+sig+") {"
            "        double[] scores = decision(row"+args+");"
            "        int best = 0;"
            "        for (int i=1;i<scores.length;i++) if (scores[i]>scores[best]) best=i;"
            "        return className(best);"
            "    }"
            "}"
            ""],newline);
    end
end
