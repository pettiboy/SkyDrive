package cn.crossdesk.mobile;

import java.nio.charset.StandardCharsets;

/** Only accept the QR wire format. A scan cannot supply a server, URL or command. */
final class PairingCode {
    final String id, name, macKey, secret, login;
    final long expires;
    private PairingCode(String id, String name, String key, String secret, String login, long expires) {
        this.id=id;
        this.name=name;
        this.macKey=key;
        this.secret=secret;
        this.login=login;
        this.expires=expires;
    }
    static PairingCode parse(String input, long now) {
        if (input == null || input.length() > 320) throw new IllegalArgumentException();
        String[] p=input.split("[|]",-1);
        if (p.length!=7 || !p[0].equals("SKY1") || !p[1].matches("[0-9]{9}") ||
            !p[2].matches("[2-9A-HJ-NP-Z]{8}") || !p[3].matches("[0-9]{10}") ||
            !p[4].matches("[0-9a-f]{64}") || !p[5].matches("[0-9a-f]{64}") ||
            !p[6].matches("([0-9a-f]{2}){1,64}")) throw new IllegalArgumentException();
        long expiry=Long.parseLong(p[3]);
        if (expiry<=now || expiry>now+180) throw new IllegalArgumentException();
        byte[] bytes=new byte[p[6].length()/2];
        for(int i=0;i<bytes.length;i++) bytes[i]=(byte)Integer.parseInt(p[6].substring(2*i,2*i+2),16);
        String mac=new String(bytes,StandardCharsets.UTF_8).replaceAll("[\\p{C}|]","").trim();
        return new PairingCode(p[1],mac.isEmpty()?"Mac":mac,p[4],p[5],"invite:"+p[2],expiry);
    }
    boolean matches(String remote, String key) {
        return secret.isEmpty() && id.equals(remote) && macKey.equals(key);
    }
    String save(String credential) {
        if (!credential.matches("[A-Za-z0-9]{6}")) throw new IllegalArgumentException();
        return id+"|"+macKey+"|"+credential+"|"+name;
    }
    static PairingCode restore(String record) {
        String[] p=record.split("[|]",-1);
        if (p.length!=4 || !p[0].matches("[0-9]{9}") || !p[1].matches("[0-9a-f]{64}") ||
            !p[2].matches("[A-Za-z0-9]{6}")) throw new IllegalArgumentException();
        return new PairingCode(p[0],p[3],p[1],"",p[2],Long.MAX_VALUE);
    }
}
