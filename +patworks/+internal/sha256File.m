function value=sha256File(file)
    %sha256File - Hash a file using portable streaming MATLAB SHA256
    %   VALUE = sha256File(FILE) reads bounded one-MiB blocks and returns a
    %   lowercase hexadecimal string. It needs no Java, .NET, MEX, Python
    %   or additional MATLAB products. File handles close on every exit.
    %
    %   The implementation follows NIST FIPS 180-4 (2015), Sections 4-6.2.
    %   DOI: 10.6028/NIST.FIPS.180-4. Additions explicitly reduce modulo
    %   2^32 because MATLAB's ordinary integer addition saturates.
    %
    %   See also handoffFileHash, bitshift, bitxor
    descriptor=fopen(file,'rb');
    if descriptor<0,error('patworks:integration:FileRead','Cannot read %s.',file);end
    cleanup=onCleanup(@()fclose(descriptor));
    state=uint32(hex2dec(['6a09e667';'bb67ae85';'3c6ef372';'a54ff53a'; ...
        '510e527f';'9b05688c';'1f83d9ab';'5be0cd19']));
    constants=uint32(hex2dec([ ...
        '428a2f98';'71374491';'b5c0fbcf';'e9b5dba5';'3956c25b';'59f111f1';'923f82a4';'ab1c5ed5'; ...
        'd807aa98';'12835b01';'243185be';'550c7dc3';'72be5d74';'80deb1fe';'9bdc06a7';'c19bf174'; ...
        'e49b69c1';'efbe4786';'0fc19dc6';'240ca1cc';'2de92c6f';'4a7484aa';'5cb0a9dc';'76f988da'; ...
        '983e5152';'a831c66d';'b00327c8';'bf597fc7';'c6e00bf3';'d5a79147';'06ca6351';'14292967'; ...
        '27b70a85';'2e1b2138';'4d2c6dfc';'53380d13';'650a7354';'766a0abb';'81c2c92e';'92722c85'; ...
        'a2bfe8a1';'a81a664b';'c24b8b70';'c76c51a3';'d192e819';'d6990624';'f40e3585';'106aa070'; ...
        '19a4c116';'1e376c08';'2748774c';'34b0bcb5';'391c0cb3';'4ed8aa4a';'5b9cca4f';'682e6ff3'; ...
        '748f82ee';'78a5636f';'84c87814';'8cc70208';'90befffa';'a4506ceb';'bef9a3f7';'c67178f2']));
    totalBytes=uint64(0);pending=zeros(0,1,'uint8');
    while true
        bytes=fread(descriptor,1048576,'*uint8');
        if isempty(bytes),break;end
        totalBytes=totalBytes+uint64(numel(bytes));
        if totalBytes>=bitshift(uint64(1),61)
            error('patworks:integration:HashLength','SHA256 requires fewer than 2^64 input bits.');
        end
        buffer=[pending;bytes]; %#ok<AGROW>
        complete=64*floor(numel(buffer)/64);
        state=compress(state,buffer(1:complete),constants);
        pending=buffer(complete+1:end);
    end
    [message,number]=ferror(descriptor);
    if number~=0 && ~feof(descriptor)
        error('patworks:integration:FileRead','Cannot read %s: %s',file,message);
    end
    bitLength=bitshift(totalBytes,3);lengthBytes=zeros(8,1,'uint8');
    for index=1:8
        lengthBytes(index)=uint8(bitand(bitshift(bitLength,-8*(8-index)),uint64(255)));
    end
    padding=zeros(mod(55-numel(pending),64),1,'uint8');
    state=compress(state,[pending;uint8(128);padding;lengthBytes],constants);
    value=string(lower(reshape(dec2hex(state,8).',1,[])));
    clear cleanup
end
function state=compress(state,bytes,constants)
    mask=uint64(4294967295);words=zeros(64,1,'uint32');
    for offset=1:64:numel(bytes)
        first=reshape(uint32(bytes(offset:offset+63)),4,16);
        words(1:16)=bitor(bitor(bitshift(first(1,:),24),bitshift(first(2,:),16)), ...
            bitor(bitshift(first(3,:),8),first(4,:))).';
        for index=17:64
            x=words(index-15);y=words(index-2);
            sigma0=bitxor(bitxor(rotate(x,7),rotate(x,18)),bitshift(x,-3));
            sigma1=bitxor(bitxor(rotate(y,17),rotate(y,19)),bitshift(y,-10));
            words(index)=uint32(bitand(uint64(words(index-16))+uint64(sigma0)+ ...
                uint64(words(index-7))+uint64(sigma1),mask));
        end
        a=state(1);b=state(2);c=state(3);d=state(4);
        e=state(5);f=state(6);g=state(7);h=state(8);
        for index=1:64
            sum1=bitxor(bitxor(rotate(e,6),rotate(e,11)),rotate(e,25));
            choice=bitxor(bitand(e,f),bitand(bitcmp(e),g));
            temp1=uint64(h)+uint64(sum1)+uint64(choice)+uint64(constants(index))+uint64(words(index));
            sum0=bitxor(bitxor(rotate(a,2),rotate(a,13)),rotate(a,22));
            majority=bitxor(bitxor(bitand(a,b),bitand(a,c)),bitand(b,c));
            temp2=uint64(sum0)+uint64(majority);
            h=g;g=f;f=e;e=uint32(bitand(uint64(d)+temp1,mask));
            d=c;c=b;b=a;a=uint32(bitand(temp1+temp2,mask));
        end
        state=uint32(bitand(uint64(state)+uint64([a;b;c;d;e;f;g;h]),mask));
    end
end
function value=rotate(value,bits)
    value=bitor(bitshift(value,-bits),bitshift(value,32-bits));
end
