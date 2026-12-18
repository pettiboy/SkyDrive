package cn.crossdesk.mobile;

import com.google.zxing.*;
import com.google.zxing.common.HybridBinarizer;
import com.google.zxing.qrcode.QRCodeReader;
import java.nio.file.*;

public class PairingCodeTest {
    public static void main(String[] args) throws Exception {
        byte[] rgba=Files.readAllBytes(Path.of(args[0],"qr.rgba"));
        int n=(int)Math.sqrt(rgba.length/4);
        for(int side:new int[]{232,464}) {
            int[] pixels=new int[side*side];
            for(int y=0;y<side;y++) for(int x=0;x<side;x++)
                pixels[y*side+x]=(rgba[(y*n/side*n+x*n/side)*4]&255)*0x10101;
            LuminanceSource source=new RGBLuminanceSource(side,side,pixels);
            String decoded=new QRCodeReader().decode(new BinaryBitmap(new HybridBinarizer(source))).getText();
            assert decoded.equals(Files.readString(Path.of(args[0],"expected.txt")));
            PairingCode code=PairingCode.parse(decoded,1777777657L);
            assert code.id.equals("123456789") && code.name.equals("Alex’s Mac");
            assert code.login.equals("invite:ABCDEF23");
            PairingCode saved=PairingCode.restore(code.save("Ab123z"));
            assert saved.secret.isEmpty() && saved.macKey.equals(code.macKey);
            assert saved.expires == Long.MAX_VALUE && saved.login.equals("Ab123z");
            assert saved.matches(code.id,code.macKey) && !code.matches(code.id,code.macKey);
            assert !saved.matches("987654321",code.macKey) && !saved.matches(code.id,"different");
            for(String bad:new String[]{decoded+"|extra",decoded.replace("123456789","example.org"),
                 decoded.replace("ABCDEF23","@abcdefg"),"https://example.org",decoded.replace("SKY1","SKY2")}) {
                try {PairingCode.parse(bad,1777777657L);throw new AssertionError();}
                catch(IllegalArgumentException expected) {}
            }
            try {PairingCode.parse(decoded,1777777777L);throw new AssertionError();}
            catch(IllegalArgumentException expected) {}
        }
        System.out.println("PASS: Core Image → ZXing, expiry, malformed input and trusted return");
    }
}
