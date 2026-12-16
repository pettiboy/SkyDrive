package cn.crossdesk.mobile;

import android.app.Activity;
import android.content.Intent;
import android.graphics.Color;
import android.os.Bundle;
import android.view.Gravity;
import android.view.WindowManager;
import android.widget.LinearLayout;
import android.widget.TextView;
import com.google.zxing.BarcodeFormat;
import com.journeyapps.barcodescanner.DecoratedBarcodeView;
import com.journeyapps.barcodescanner.DefaultDecoderFactory;
import com.journeyapps.barcodescanner.CameraPreview;
import java.util.Collections;

/** In-process, QR-only scanner. No image or credential is saved to disk. */
public final class ScanActivity extends Activity {
    private DecoratedBarcodeView scanner;
    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_SECURE);
        MobileUi ui = new MobileUi(this);
        LinearLayout layout=ui.column();
        layout.setBackgroundColor(0xff101d31);
        layout.setPadding(0,ui.dp(38),0,ui.dp(38));
        TextView title=ui.text("Scan your Mac’s code",20,true);
        title.setGravity(Gravity.CENTER);
        title.setTextColor(Color.WHITE);
        layout.addView(title,ui.size(-1,60));
        scanner=new DecoratedBarcodeView(this);
        scanner.setStatusText("Fit the SkyDrive QR code inside the frame.");
        scanner.getBarcodeView().setDecoderFactory(new DefaultDecoderFactory(
            Collections.singleton(BarcodeFormat.QR_CODE)));
        scanner.getBarcodeView().addStateListener(new CameraPreview.StateListener() {
            public void previewSized() {}
            public void previewStarted() {}
            public void previewStopped() {}
            public void cameraClosed() {}
            public void cameraError(Exception error) {
                if (!isFinishing()) {setResult(RESULT_FIRST_USER);finish();}
            }
        });
        layout.addView(scanner,new LinearLayout.LayoutParams(-1,0,1));
        layout.addView(ui.action("Cancel",Color.WHITE,this::finish),ui.size(-1,52));
        setContentView(layout);
        scanner.decodeSingle(result -> {
            if (isFinishing()) return;
            setResult(RESULT_OK,new Intent().putExtra("scan",result.getText()));
            finish();
        });
    }
    @Override protected void onResume() {
        super.onResume();
        if (checkSelfPermission(android.Manifest.permission.CAMERA) != android.content.pm.PackageManager.PERMISSION_GRANTED) { finish(); return; }
        scanner.resume();
    }
    @Override protected void onPause() { scanner.pause(); super.onPause(); }
}
